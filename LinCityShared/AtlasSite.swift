import CitySimulation
import SwiftUI

struct AtlasSiteLayout {
    let kind: BuildingKind
    private let origin = Position(0, 0)

    var market: Position? {
        kind.usesNearbyMarket ? Position(kind.rules.side + 2, 0) : nil
    }

    var loading: [Position] { kind.transportLoadingPositions(at: origin) }

    var connections: [Position] {
        guard kind.usesNearbyMarket || kind.isTransport else { return loading }
        let side = kind.rules.side
        return (0..<(4 * side)).map { origin.perimeterPoint($0, side: side) }
    }

    var water: [Position] {
        guard kind == .port else { return [] }
        return (0..<kind.rules.side).map { Position(kind.rules.side, $0) }
    }
}

struct AtlasSite: View {
    let kind: BuildingKind
    let tiles: (any TileSet)?

    nonisolated private static let cell: CGFloat = 30

    var body: some View {
        let layout = AtlasSiteLayout(kind: kind)
        let side = kind.rules.side
        let margin = 1
        let columns = layout.market.map { $0.x + 2 + margin } ?? (side + margin)
        let rows = max(side + margin, 3)
        let width = CGFloat(columns + margin) * Self.cell
        let height = CGFloat(rows + margin) * Self.cell
        let road = kind.isTransport ? kind.rawValue : "road"
        let sprite = kind.isTransport ? road + "ludr" : kind.tile
        let names: Set<String> = ["green", "waterud", road + "ud", road + "lr", sprite, BuildingKind.market.tile]
        let graphics = Dictionary(uniqueKeysWithValues: names.compactMap { name in
            tiles?[name].map { (name, Image(decorative: $0.image, scale: 1).interpolation(.none)) }
        })

        VStack(alignment: .leading, spacing: 8) {
            Canvas { context, _ in
                func draw(_ sprite: String, at point: Position, size: Int = 1) {
                    guard let graphic = graphics[sprite] else { return }
                    context.draw(graphic, in: Self.rect(point, side: size))
                }

                for y in -margin..<rows {
                    for x in -margin..<columns {
                        draw("green", at: Position(x, y))
                    }
                }
                for point in layout.water { draw("waterud", at: point) }
                for point in layout.connections {
                    let sideEdge = point.x < 0 || point.x >= side
                    let vertical = kind.isTransport ? !sideEdge : sideEdge
                    draw(road + (vertical ? "ud" : "lr"), at: point)
                }
                draw(sprite, at: Position(0, 0), size: side)
                if let market = layout.market { draw(BuildingKind.market.tile, at: market, size: 2) }

                for point in layout.loading {
                    let border = Self.rect(point, side: 1).insetBy(dx: 2, dy: 2)
                    context.stroke(Path(roundedRect: border, cornerRadius: 3), with: .color(.black), lineWidth: 4)
                    context.stroke(Path(roundedRect: border, cornerRadius: 3), with: .color(.yellow), lineWidth: 2)
                }
            }
            .frame(width: width, height: height)
            .background(Color(red: 0.27, green: 0.39, blue: 0.23))
            .clipShape(.rect(cornerRadius: 10))
            .accessibilityLabel("\(kind.title) site diagram")

            if !layout.connections.isEmpty {
                Label(transportLegend(for: layout), systemImage: "road.lanes")
            }
            if !layout.loading.isEmpty {
                Label(
                    kind == .coalPlant
                        ? "Gold outlines mark cargo loading at the second cell on the north and west edges."
                        : "Gold outlines mark cargo loading at the first cell on the north and west edges.",
                    systemImage: "square.dashed"
                )
            }
            if layout.market != nil {
                let range = Position.localRangeRadius
                Label(
                    layout.loading.isEmpty
                        ? "Trades directly with markets within \(range) cells on each axis."
                        : "Markets within \(range) cells on each axis can supply workers directly.",
                    systemImage: "storefront"
                )
            }
            if !layout.water.isEmpty {
                Label("River required on the east edge.", systemImage: "water.waves")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(width: max(width, 178), alignment: .leading)
    }

    private func transportLegend(for layout: AtlasSiteLayout) -> String {
        if kind.isTransport { return "Connects in all four directions." }
        if !layout.loading.isEmpty {
            return kind.usesNearbyMarket
                ? "Any road shown can supply workers."
                : "Road tiles show where to connect freight transport."
        }
        return "Road tiles show valid transport connections."
    }

    nonisolated private static func rect(_ point: Position, side: Int) -> CGRect {
        CGRect(x: CGFloat(point.x + 1) * cell, y: CGFloat(point.y + 1) * cell,
               width: CGFloat(side) * cell, height: CGFloat(side) * cell)
    }
}
