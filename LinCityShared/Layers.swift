import CitySimulation
import SwiftUI

/// Display values in the map's sRGB color space.
enum MapColor {
    case green, orange, red, gray

    var rgba: SIMD4<UInt8> {
        switch self {
        case .green: SIMD4(48, 209, 88, 255)
        case .orange: SIMD4(255, 159, 10, 255)
        case .red: SIMD4(255, 69, 58, 255)
        case .gray: SIMD4(128, 128, 128, 255)
        }
    }
}

enum Layer: String, CaseIterable, Codable {
    case normal = "Terrain"
    case pollution = "Pollution"
    case jobs = "Unemployment"
    case hunger = "Starvation"
    case housing = "Housing Occupancy"
    case power = "Power"
    case fire = "Fire protection"
    case health = "Health"
    case cricket = "Cricket"
    case coal = "Coal"
    case transitCapacity = "Transit Capacity"

    var legend: String {
        switch self {
        case .normal: "Natural terrain and buildings"
        case .pollution: "Green <4   ·   Amber 4–599   ·   Red ≥600"
        case .jobs: "Red <−20   ·   Amber −20…9   ·   Green ≥10"
        case .hunger: "Red <20 days   ·   Amber 20–99   ·   Green healthy"
        case .housing:
            "Green: room  ·  Amber: at threshold  ·  Red: overcrowded\nZoom in for service markers. Green: present  ·  Gray: missing  ·  Amber: unknown\nF food  J jobs  P power  G goods  H health  C cricket  S fire safety"
        case .power:
            "Green industrial   ·   Amber local   ·   Red unavailable\nCosts 1 unit per grid per active day."
        case .fire, .health, .cricket: "Green covered   ·   Red unserved"
        case .coal: "Gray none   ·   Amber 1–4,999   ·   Green ≥5,000"
        case .transitCapacity: "Gray empty   ·   Green below 75%   ·   Amber 75% to below full   ·   Red full"
        }
    }

    func tint(_ city: Simulation, at p: Position, cell: Cell, transitResource: Commodity = .ore) -> MapColor? {
        switch self {
        case .normal: nil
        case .pollution: cell.pollution < 4 ? .green : cell.pollution < 600 ? .orange : .red
        case .jobs:
            switch city.employmentBand(at: p) {
            case .low: .red
            case .mixed: .orange
            case .high: .green
            case nil: nil
            }
        case .hunger:
            switch city.starvationBand(at: p) {
            case .recent: .red
            case .recovering: .orange
            case .healthy: .green
            case nil: nil
            }
        case .housing:
            if let home = city.world.building(at: p), let occupancy = HousingOccupancy(home) {
                occupancy.tint
            } else {
                nil
            }
        case .power:
            switch city.powerAccess(at: p) {
            case .unavailable: .red
            case .industrial: .green
            case .localOnly: .orange
            }
        case .fire: cell.coverage.contains(.fire) ? .green : .red
        case .health: cell.coverage.contains(.health) ? .green : .red
        case .cricket: cell.coverage.contains(.cricket) ? .green : .red
        case .coal:
            switch city.world.coalBand(at: p) {
            case .empty: .gray
            case .low: .orange
            case .high: .green
            case nil: nil
            }
        case .transitCapacity:
            transitCapacityTint(transitResource, in: city.world.building(at: p))
        }
    }

    private func transitCapacityTint(_ resource: Commodity, in building: Building?) -> MapColor? {
        guard let building, building.kind.isTransport, let limit = building.kind.capacity?[resource] else { return nil }
        let stock = building.inventory[resource]
        if stock == 0 { return .gray }
        if stock >= limit { return .red }
        return stock * 4 >= limit * 3 ? .orange : .green
    }
}

struct TransitCapacityPicker: View {
    @Bindable var game: Game

    var body: some View {
        Picker("Resource", selection: $game.transitResource) {
            ForEach(Commodity.allCases, id: \.self) { resource in
                Text(resource.rawValue.capitalized).tag(resource)
            }
        }
        .pickerStyle(.menu)
        .accessibilityValue(game.transitResource.rawValue.capitalized)
        .accessibilityIdentifier("transitCapacity.resource")
    }
}

/// Sprite suffixes follow the original asset names. Bits run west, north, east, south.
enum Connections {
    static let water = [
        "", "l", "u", "lu", "r", "lr", "ur", "lur",
        "d", "ld", "ud", "lud", "rd", "lrd", "urd", "lurd",
    ]
    static let transport = [
        "lr", "lr", "ud", "lu", "lr", "lr", "ur", "lur",
        "ud", "ld", "ud", "lud", "dr", "ldr", "udr", "ludr",
    ]
    static let power = [
        "h", "h", "v", "lu", "h", "h", "ru", "lur",
        "v", "ld", "v", "ldu", "rd", "ldr", "udr", "ludr",
    ]

    static func mask(at p: Position, joins: (Position) -> Bool) -> Int {
        var result = 0
        if joins(Position(p.x - 1, p.y)) { result |= 1 }
        if joins(Position(p.x, p.y - 1)) { result |= 2 }
        if joins(Position(p.x + 1, p.y)) { result |= 4 }
        if joins(Position(p.x, p.y + 1)) { result |= 8 }
        return result
    }

    static func waterTile(at p: Position, in world: World) -> String {
        let index = mask(at: p) { neighbor in
            let terrain = world.cell(at: neighbor)?.terrain
            if terrain == .water || terrain == .river { return true }
            // Water meets a port's east quay directly, without a natural bank.
            return neighbor.x < p.x && world.building(at: neighbor)?.kind == .port
        }
        return "water" + water[index]
    }
}
