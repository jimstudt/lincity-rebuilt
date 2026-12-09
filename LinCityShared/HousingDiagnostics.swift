import CitySimulation
import SwiftUI

struct HousingOccupancy {
    let population: Int
    let threshold: Int

    init?(_ building: Building) {
        guard let threshold = building.kind.residenceLimit else { return nil }
        population = building.population
        self.threshold = threshold
    }

    var tint: MapColor {
        if population > threshold { return .red }
        if population == threshold { return .orange }
        return .green
    }
}

struct HousingDiagnosticOverlay: View {
    let game: Game

    private struct MarkerRow {
        let position: CGPoint
        let conditions: [Bool?]
    }

    var body: some View {
        if game.layer == .housing && game.camera.cellSize >= 22 {
            let rows = visibleRows
            let abbreviations = ["F", "J", "P", "G", "H", "C", "S"]
            Canvas { context, _ in
                for row in rows {
                    let strip = CGRect(x: row.position.x - 33, y: row.position.y, width: 66, height: 13)
                    context.fill(Path(roundedRect: strip, cornerRadius: 4), with: .color(.black.opacity(0.85)))
                    for (index, condition) in row.conditions.enumerated() {
                        let color: Color = switch condition {
                        case true?: .green
                        case false?: Color(white: 0.68)
                        case nil: .orange
                        }
                        let label = Text(abbreviations[index]).font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(color)
                        context.draw(label, at: CGPoint(x: strip.minX + 6 + CGFloat(index) * 9, y: strip.midY))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var visibleRows: [MarkerRow] {
        let camera = game.camera
        let world = game.city.world
        let viewport = CGRect(origin: .zero, size: camera.size)
        return world.buildings.values.compactMap { home in
            guard home.kind.isResidence else { return nil }
            let bounds = camera.rect(home.origin, side: home.kind.rules.side)
            guard bounds.intersects(viewport) else { return nil }
            let coverage = world.cell(at: home.origin)?.coverage ?? []
            return MarkerRow(
                position: CGPoint(x: bounds.midX, y: bounds.minY + 2),
                conditions: [
                    home.isFed, home.isEmployed, home.isPowered, home.hadHouseholdGoods,
                    coverage.contains(.health), coverage.contains(.cricket), coverage.contains(.fire),
                ]
            )
        }
    }
}
