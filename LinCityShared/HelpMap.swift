import CitySimulation
import SwiftUI

/// Coordinates are map cells, measured from the upper left. Each building is
/// placed once. Its footprint comes from the same sprite used by the game.
struct HelpMap {
    struct Placement {
        let tile: String
        let x, y: Int
    }

    let title: String
    let caption: String
    let placements: [Placement]

    init(_ title: String, _ caption: String, _ sites: [Placement]) {
        self.title = title
        self.caption = caption
        placements = sites
    }

    func image(using tiles: any TileSet) -> CGImage? {
        guard let grass = tiles["green"]?.image else { return nil }
        let cell = grass.width
        var width = 0, height = 0
        var sprites: [(CGImage, Int, Int)] = []
        for site in placements {
            guard let image = tiles[site.tile]?.image else { return nil }
            let x = (site.x + 1) * cell, y = (site.y + 1) * cell
            width = max(width, x + image.width + cell)
            height = max(height, y + image.height + cell)
            sprites.append((image, x, y))
        }
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for y in stride(from: 0, to: height, by: cell) {
            for x in stride(from: 0, to: width, by: cell) {
                context.draw(grass, in: CGRect(x: x, y: y, width: cell, height: cell))
            }
        }
        for (image, x, y) in sprites {
            context.draw(image, in: CGRect(x: x, y: height - y - image.height, width: image.width, height: image.height))
        }
        return context.makeImage()
    }
}

extension HelpPage {
    var maps: [HelpMap] {
        typealias Site = HelpMap.Placement
        func at(_ tile: String, _ x: Int, _ y: Int) -> Site { Site(tile: tile, x: x, y: y) }
        func row(_ x: Int, _ y: Int, _ tiles: String...) -> [Site] {
            tiles.enumerated().map { at($1, x + $0, y) }
        }
        func column(_ x: Int, _ y: Int, _ tiles: String...) -> [Site] {
            tiles.enumerated().map { at($1, x, y + $0) }
        }

        switch self {
        case .topic(.welcome), .topic(.village):
            return [HelpMap("A starter village",
                "The farm and homes share a market above the track. The pottery draws on the two wooded communes below. Add the ore mine at the right when you need more ore.",
                [at("farm11", 4, 0), at("resmedlow", 8, 1), at("pottery4", 4, 4), at("market-med", 8, 4),
                 at("trackur", 0, 7), at("commune8", 1, 7), at("trackur", 5, 7), at("commune8", 6, 7), at("oremine2", 11, 7)]
                + row(0, 6, "trackdr", "trackldr", "tracklr", "tracklr", "tracklr", "trackldr",
                      "trackldr", "tracklr", "tracklr", "tracklr", "tracklr", "trackld"))]
        case .topic(.transport), .topic(.localTrade), .building(.residenceLL):
            return [HelpMap("Walking distance",
                "Measure from the upper-left squares. The left home is ten cells from the market and misses it. The middle and right homes can trade with it across open grass.",
                [at("reslowlow", 0, 0), at("resmedlow", 10, 0), at("reshilow", 15, 0), at("market-full", 10, 4)])]
        case .building(.market), .topic(.jobs):
            return [HelpMap("Workers across the fields",
                "The home on the right supplies workers to the market. The market sends them to the unfinished monument on the left. This layout still needs a food supply.",
                [at("monument2", 0, 1), at("market-low", 9, 1), at("resmedlow", 18, 0)])]
        case .building(.farm), .topic(.food):
            return [HelpMap("Can the farm reach its market?",
                "The left farm is five cells from its market. The right farm is ten cells from its market, one too far for direct delivery. Both farms need workers for a good yield.",
                [at("farm3", 0, 0), at("market-full", 5, 1), at("farm7", 15, 0), at("market-low", 25, 1)])]
        case .building(.commune):
            return [HelpMap("Two ways to reach a commune",
                "The track touches the north edges of both communes. The short bend beside the second also reaches its west edge. Any side works.",
                row(0, 0, "tracklr", "tracklr", "tracklr", "tracklr", "tracklr", "tracklr", "tracklr", "tracklr",
                    "tracklr", "tracklr", "tracklr", "tracklr", "trackldr", "tracklr", "tracklr", "tracklr", "tracklr", "tracklr")
                + [at("commune1", 3, 1), at("trackur", 12, 1), at("commune1", 13, 1)])]
        case .building(.monument):
            return [HelpMap("A separate construction site",
                "Bring workers along a track to a market beside the monument. Put this pair outside the range of busy neighborhood markets to limit competition for workers.",
                (0..<9).map { at("tracklr", $0, 0) } + [at("market-med", 9, 0), at("monument4", 11, 0)])]
        case .building(.coalMine), .topic(.freight), .topic(.coal):
            return [HelpMap("Three routes, two loading points",
                "The upper road feeds the plant on the left from the mine on the right. Rail reaches the mine from above. The road up from the market passes between the two sites but misses both loading points.",
                row(5, 0, "raildr", "raillr", "raillr", "raillr", "raillr")
                + row(1, 1, "roaddr", "roadlr", "roadlr", "roadlr", "coalmine-full")
                + [at("powerscoal-full", 0, 2), at("market-full", 3, 7)]
                + column(4, 4, "roadud", "roadud", "roadud"))]
        case .building(.coalPlant):
            return [HelpMap("Separate wire and coal connections",
                "Power leaves at the upper-left corner. The railway above and the road on the left meet the coal entrances one square farther along each edge.",
                row(1, 0, "powerlhl", "powerlhl", "powerlldl")
                + row(3, 1, "powerlvl", "raildr", "raillr", "raillr", "raillr")
                + row(0, 2, "powerlhl", "powerlhl", "powerlhl", "powerscoal-full")
                + row(1, 3, "roaddr", "roadlr") + [at("roadud", 1, 4)])]
        case .building(.lightIndustry):
            return [HelpMap("Shared workers, separate freight",
                "The market can supply workers to both factories. Each factory has a road and a railway at its upper-left corner for ore, steel and goods.",
                column(2, 0, "railud", "railud") + row(0, 2, "roadlr", "roadlr", "industrylm1")
                + row(11, 1, "raildr", "raillr", "raillr", "raillr")
                + column(10, 2, "roaddr", "roadud", "roadud", "roadud")
                + [at("market-full", 6, 3), at("industrylm1", 11, 2)])]
        case .building(.heavyIndustry), .topic(.steel):
            return [HelpMap("Supplying a steel works",
                "Rail carries ore in and steel out. The market below supplies workers. The wired substation on the right can supply industrial power.",
                row(0, 1, "raillr", "raillr", "industryhm1") + row(0, 7, "roadlr", "roadlr")
                + [at("market-full", 2, 6), at("substation-G", 8, 1)]
                + row(8, 0, "powerlrdl", "powerlhl", "powerlhd", "powerlhl", "powerlhl", "powerlhd", "powerlhl"))]
        case .building(.recycling):
            return [HelpMap("Waste in, ore out",
                "Both routes meet the sorting shed at its upper-left corner. Keep space on the network for the recovered ore.",
                row(1, 0, "roaddr", "roadlr", "roadlr") + column(0, 1, "raildr", "railud", "railud")
                + [at("recycle-centre", 1, 1)])]
        case .building(.port):
            return [HelpMap("The dock gate and river",
                "The road reaches the upper-left gate from the west. River water touches all four cells of the dock’s east edge.",
                row(0, 1, "roadlr", "roadlr", "ex_port") + column(6, 0, "waterd", "waterlud", "waterlud", "waterlud", "waterlur")
                + [at("waterl", 7, 4)])]
        case .building(.solarPlant), .building(.substation), .topic(.power):
            return [HelpMap("From solar panels to homes",
                "The line carries electricity from the solar plant to the substation. The homes below are in its service area and need no wire of their own.",
                row(2, 1, "powerlrdl", "powerlhl", "powerlhd", "powerlhl", "powerssolar")
                + [at("powerlvl", 6, 0), at("substation-G", 2, 2), at("resmedlow", 0, 6)])]
        case .building(.windmill):
            return [HelpMap("Local power and grid power",
                "The wooden windmill on the left serves nearby homes and farms. The modern turbine on the right can feed a grid through its upper-left terminal.",
                [at("windmill1w", 0, 1), at("windmill1g", 6, 1)] + row(4, 0, "powerlhl", "powerlhd", "powerlldl"))]
        case .topic(.crossings), .building(.water):
            return [HelpMap("A road across the river",
                "Clear only the strip of water that the road needs. The river remains on either side of the crossing.",
                [at("waterd", 1, 0)] + row(1, 1, "waterurd", "waterld") + row(1, 2, "waterur", "waterlu")
                + (0..<5).map { at("roadlr", $0, 3) } + row(2, 4, "waterrd", "waterld") + row(2, 5, "waterur", "waterlu")),
                Self.riverWires]
        case .topic(.wires), .building(.powerLine):
            return [HelpMap("Under roads and rail",
                "The wire ends line up directly across each single transport square. Both horizontal lines conduct power, even where the railway bends nearby.",
                row(0, 1, "powerlhl", "powerlhl", "powerlhl", "roadud", "powerlhl", "powerlhl")
                + [at("roadud", 3, 0), at("roadud", 3, 2)] + row(2, 4, "raillr", "railld")
                + row(0, 5, "powerlhl", "powerlhl", "powerlhl", "railud", "powerlhl", "powerlhl")
                + row(2, 6, "raillr", "raillur", "raillr")), Self.riverWires]
        default: return []
        }
    }

    private static var riverWires: HelpMap {
        // The upper crossing spans one cell. At the bottom the north and
        // east wires cannot turn a corner inside the water.
        let banks = [1...2, 1...2, 2...2, 2...3, 1...2, 2...3, 2...3, 3...4, 3...4]
        let water = banks.enumerated().flatMap { y, range in range.map { Position($0, y) } }
        var sites: [HelpMap.Placement] = water.map { point in
            let mask = Connections.mask(at: point, joins: water.contains)
            return .init(tile: "water" + Connections.water[mask], x: point.x, y: point.y)
        }
        for x in [0, 1, 3, 4] { sites.append(.init(tile: "powerlhl", x: x, y: 2)) }
        for x in [0, 1, 2, 5, 6] { sites.append(.init(tile: "powerlhd", x: x, y: 7)) }
        for y in [5, 6] { sites.append(.init(tile: "powerlvd", x: 4, y: y)) }
        return HelpMap("One water square or two?",
            "The bright line at the top reaches across one river square. Below, two squares block the crossing. The wire from the north can’t turn under the water to meet the one on the right.", sites)
    }
}

struct HelpMaps: View {
    let page: HelpPage
    let choice: TileSetChoice

    var body: some View {
        ForEach(page.maps, id: \.title) { map in
            if let tiles = try? Tiles.forChoice(choice).get(), let image = map.image(using: tiles) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(map.title).font(.headline).accessibilityAddTraits(.isHeader)
                    Image(image, scale: 1, label: Text(map.title))
                        .resizable().interpolation(.none).scaledToFit()
                        .frame(maxWidth: CGFloat(image.width) * 2)
                        .clipShape(.rect(cornerRadius: 8))
                        .accessibilityIdentifier("help.map." + map.title)
                    Text(map.caption).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
}
