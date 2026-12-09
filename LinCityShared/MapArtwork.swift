import CitySimulation
import Foundation

/// Resolves the appearance of the current city without advancing its simulation.
struct MapArtwork {
    let city: Simulation
    private let milliseconds: Int64

    init(city: Simulation) {
        self.city = city
        let time = city.artworkTime.components
        milliseconds = time.seconds * 1_000 + time.attoseconds / 1_000_000_000_000_000
    }

    private func frame(every interval: Int64, count: Int64) -> Int {
        Int(milliseconds / interval % count)
    }

    func tile(for building: Building) -> String {
        let world = city.world
        let origin = building.origin
        let stock = building.inventory
        switch building.kind {
        case .track, .road, .rail:
            let mask = Connections.mask(at: origin) { point in
                guard let neighbor = world.building(at: point) else { return false }
                if neighbor.kind.isTransport { return true }
                guard building.kind == .road else { return false }
                // These sprites have paved approaches at their cargo loading positions.
                switch neighbor.kind {
                case .oreMine, .coalMine, .coalPlant, .lightIndustry, .heavyIndustry, .recycling, .landfill, .port:
                    return neighbor.transportLoadingPositions.contains(origin)
                default:
                    return false
                }
            }
            return building.kind.rawValue + Connections.transport[mask]
        case .powerLine:
            let mask = Connections.mask(at: origin) { point in
                world.powerNeighbor(from: origin, toward: point) != nil
            }
            let powered = powerStatus(at: origin) != .deficit
            let pulse = (city.day % 25 + origin.x + origin.y) % 25 == 0
            return "powerl" + Connections.power[mask] + (powered && pulse ? "l" : "d")
        case .farm:
            guard building.previousActivity > 200 else { return "farm0" }
            // Stagger the crop rotation by site without consuming simulation randomness.
            let stagger = (origin.x * 37 + origin.y * 53) % 4_800
            let dayInRotation = (city.day % 4_800 + stagger) % 4_800
            return "farm\(1 + dayInRotation / 300)"
        case .commune:
            let first = building.usesAlternateCommuneAnimation == true ? 8 : 1
            return "commune\(first + frame(every: 750, count: 6))"
        case .market:
            guard let capacity = building.kind.capacity?.food else { return building.kind.tile }
            if stock.food == 0 && stock.jobs == 0 { return "market-empty" }
            if stock.food < capacity / 10 { return "market-low" }
            return stock.food < capacity - capacity / 4 ? "market-med" : "market-full"
        case .coalMine, .coalPlant:
            let mine = building.kind == .coalMine
            let prefix = mine ? "coalmine-" : "powerscoal-"
            if stock.coal > 80_000 { return prefix + "full" }
            if stock.coal > 50_000 { return prefix + "med" }
            return prefix + (stock.coal > (mine ? 0 : 10_000) ? "low" : "empty")
        case .oreMine:
            let reserve = building.remainingReserve
                ?? building.footprint.reduce(0) { $0 + (world.cell(at: $1)?.ore ?? 0) }
            let band = 7 * (min(16_000, reserve) + 1_500) / 16_000
            return "oremine\(8 - band)"
        case .lightIndustry:
            let band = building.previousActivity
            if band == 0 { return "industrylq1" }
            let output = band > 80 ? "h" : band > 55 ? "m" : band > 25 ? "l" : "q"
            return "industryl\(output)\(1 + frame(every: 290, count: 4))"
        case .heavyIndustry:
            let band = building.previousActivity
            if band == 0 { return "industryhc" }
            let output = band > 80 ? "h" : band > 30 ? "m" : "l"
            return "industryh\(output)\(1 + frame(every: 290, count: 8))"
        case .windmill:
            let color = building.isLocalWindmill ? "w" : powerColor(at: origin).lowercased()
            return "windmill\(max(1, building.windmillAnimationFrame))\(color)"
        case .substation:
            return "substation-" + powerColor(at: origin)
        case .blacksmith, .mill, .pottery:
            return building.kind.rawValue + String(building.workshopAnimationFrame)
        case .fireStation:
            return "firestation\(building.coverageAnimationFrame(at: city.artworkTime) ?? 1)"
        case .cricketPitch:
            return "cricket\(building.coverageAnimationFrame(at: city.artworkTime) ?? 1)"
        case .monument:
            if stock.jobs < 17_500 { return "monument0" }
            return "monument\(max(1, min(5, stock.jobs / 70_000)))"
        case .rocketPad:
            guard let rocket = building.rocket else { return building.kind.tile }
            if rocket.hasFlown { return "rocketflown" }
            switch rocket.progress {
            case ..<25: return "rocket1"
            case ..<60: return "rocket2"
            case ..<90: return "rocket3"
            case ..<100: return "rocket4"
            default: return "rocket\(5 + frame(every: 450, count: 3))"
            }
        case .landfill:
            return "tip\(min(8, stock.waste / 1_250_000))"
        default:
            return building.kind.tile
        }
    }

    var fireTile: String { "fire\(1 + frame(every: 350, count: 5))" }

    func recoveryTile(at point: Position) -> String {
        let days = city.world.fires[point]?.recoveryDays ?? 0
        return "firedone\(1 + max(0, days - 1) / 3_000)"
    }

    private func powerStatus(at point: Position) -> PowerStatus {
        city.power.grid(at: point)?.status ?? .deficit
    }

    private func powerColor(at point: Position) -> String {
        switch powerStatus(at: point) {
        case .deficit: "R"
        case .marginal: "RG"
        case .adequate: "G"
        }
    }

    static let buildingVariants: [BuildingKind: [String]] = [
        .farm: numbered("farm", 0...16),
        .commune: numbered("commune", 1...6) + numbered("commune", 8...13),
        .market: ["market-empty", "market-low", "market-full"],
        .coalMine: ["coalmine-empty", "coalmine-low", "coalmine-full"],
        .coalPlant: ["powerscoal-empty", "powerscoal-low", "powerscoal-full"],
        .oreMine: numbered("oremine", 1...8),
        .lightIndustry: ["q", "l", "m", "h"].flatMap { numbered("industryl" + $0, 1...4) },
        .heavyIndustry: ["industryhc"] + ["l", "m", "h"].flatMap { numbered("industryh" + $0, 1...8) },
        .windmill: (1...3).flatMap { n in ["w", "r", "rg", "g"].map { "windmill\(n)\($0)" } },
        .substation: ["substation-R", "substation-RG"],
        .blacksmith: numbered("blacksmith", 0...6),
        .mill: numbered("mill", 0...6),
        .pottery: numbered("pottery", 0...10),
        .fireStation: numbered("firestation", 1...10),
        .cricketPitch: numbered("cricket", 1...7),
        .monument: numbered("monument", 0...5),
        .rocketPad: numbered("rocket", 1...7) + ["rocketflown"],
        .landfill: numbered("tip", 0...8),
    ]

    static func numbered(_ prefix: String, _ frames: ClosedRange<Int>) -> [String] {
        frames.map { prefix + String($0) }
    }
}
