import MetalKit
import Testing

@testable import CitySimulation
@testable import LinCity

/// Render through the production pipeline into readable storage. No screen recording permission is needed.
@MainActor struct MapPixels {
    let width: Int
    let height: Int
    private let pixels: [SIMD4<UInt8>]

    init(_ game: Game, overview: Bool = false, scale: Int = 1, renderer: MapRenderer? = nil) throws {
        let renderer = try renderer ?? MapRenderer.forTileSet(game.tileSetChoice).get()
        let width = (overview ? 300 : Int(game.camera.size.width)) * scale
        let height = (overview ? 300 : Int(game.camera.size.height)) * scale
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .renderTarget
        let texture = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let command = try renderer.render(game, overview: overview, into: texture)
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { throw error }
        try #require(command.status == .completed)
        var output = Array(repeating: SIMD4<UInt8>.zero, count: width * height)
        output.withUnsafeMutableBytes { bytes in
            texture.getBytes(
                bytes.baseAddress!, bytesPerRow: width * 4,
                from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        self.width = width
        self.height = height
        pixels = output
    }

    subscript(x: Int, y: Int) -> SIMD4<UInt8> {
        let bgra = pixels[y * width + x]
        return SIMD4(bgra.z, bgra.y, bgra.x, bgra.w)
    }

    func image() throws -> CGImage {
        let data = pixels.withUnsafeBytes { Data($0) }
        let provider = try #require(CGDataProvider(data: data as CFData))
        let format = CGBitmapInfo.byteOrder32Little.union(
            CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
        return try #require(
            CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: format,
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }
}

private struct DitheredFarmTiles: TileSet {
    let base: any TileSet
    let farm: TileSprite

    subscript(_ name: String) -> TileSprite? { name == "farm0" ? farm : base[name] }
}

@MainActor struct MetalMapTests {
    @Test("The Metal atlas preserves artwork colors and masks exposed grass")
    func atlas() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let tiles = try Tiles.defaultTiles.get()
        let atlas = try MapAtlas(device: device, tiles: tiles)
        let grass = try #require(tiles["green"]).rgba
        let cell = Tiles.cellSide
        for (name, side) in Tiles.sizes {
            let sprite = try #require(tiles[name])
            let origin = try atlas.origin(name)
            var pixels = Data(count: side * side * 4)
            pixels.withUnsafeMutableBytes { bytes in
                atlas.texture.getBytes(
                    bytes.baseAddress!, bytesPerRow: side * 4,
                    from: MTLRegionMake2D(Int(origin.x), Int(origin.y), side, side), mipmapLevel: 0)
            }
            var expected = sprite.rgba
            if name.hasPrefix("powerl") || name.hasPrefix("substation-")
                || name.hasPrefix("oremine")
                || ["parkland-plane", "powerssolar", "shanty"].contains(name) {
                for y in 0..<side {
                    for x in 0..<side {
                        let offset = (y * side + x) * 4
                        let background = (y % cell * cell + x % cell) * 4
                        if sprite.rgba[offset..<(offset + 4)] == grass[background..<(background + 4)] {
                            expected[offset + 3] = 0
                        }
                    }
                }
                #expect(expected != sprite.rgba, "No grass background found for \(name)")
            }
            #expect(pixels == expected, "Artwork mismatch for \(name)")
        }
    }

    @Test("Exposed grass on developed tiles renders like empty grass")
    func spriteGrass() throws {
        let game = Game(seed: 17)
        game.city.world = World()
        let sites: [(BuildingKind, Position)] = [
            (.powerLine, Position(20, 20)), (.park, Position(21, 20)), (.substation, Position(22, 20)),
            (.solarPlant, Position(26, 20)),
            (.oreMine, Position(30, 20)),
        ]
        let shanty = Position(24, 20)
        game.camera.scale = 16
        game.camera.size = CGSize(width: 224, height: 64)
        game.camera.center = CGPoint(x: 27, y: 22)
        let bare = try MapPixels(game)
        for (kind, origin) in sites {
            game.city.world.install(Building(kind, at: origin))
        }
        for point in shanty.square(side: 2) {
            game.city.world[point].terrain = .shanty(origin: shanty)
        }
        let built = try MapPixels(game)
        let tiles = try Tiles.defaultTiles.get()
        let grass = try #require(tiles["green"]).rgba
        let artwork = MapArtwork(city: game.city)
        let cell = Tiles.cellSide
        let sprites = try sites.map { _, origin in
            let building = try #require(game.city.world.buildings[origin])
            return (artwork.tile(for: building), origin)
        } + [("shanty", shanty)]
        for (name, origin) in sprites {
            let sprite = try #require(tiles[name])
            let side = sprite.image.width
            for y in 0..<side {
                for x in 0..<side {
                    let offset = (y * side + x) * 4
                    let background = (y % cell * cell + x % cell) * 4
                    let column = (origin.x - 20) * cell + x
                    let expected = sprite.rgba[offset..<(offset + 4)] == grass[background..<(background + 4)]
                        ? bare[column, y]
                        : SIMD4(sprite.rgba[offset], sprite.rgba[offset + 1], sprite.rgba[offset + 2], 255)
                    if built[column, y] != expected {
                        Issue.record("Incorrect \(name) pixel at \(x), \(y)")
                        return
                    }
                }
            }
        }
    }

    @Test("Repeating terrain samples the opposite edge at every atlas level", arguments: ["green", "waterlurd"])
    func repeatingTerrainWraps(name: String) throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let atlas = try MapAtlas(device: device, tiles: Tiles.defaultTiles.get())
        let origin = try atlas.origin(name)
        for level in 0..<atlas.texture.mipmapLevelCount {
            let side = Tiles.cellSide >> level
            let width = side + 2
            var pixels = Array(repeating: SIMD4<UInt8>.zero, count: width * width)
            pixels.withUnsafeMutableBytes { bytes in
                atlas.texture.getBytes(
                    bytes.baseAddress!, bytesPerRow: width * 4,
                    from: MTLRegionMake2D(
                        (Int(origin.x) >> level) - 1, (Int(origin.y) >> level) - 1, width, width),
                    mipmapLevel: level)
            }
            for i in 0..<width {
                #expect(pixels[i] == pixels[side * width + i])
                #expect(pixels[(side + 1) * width + i] == pixels[width + i])
                #expect(pixels[i * width] == pixels[i * width + side])
                #expect(pixels[i * width + side + 1] == pixels[i * width + 1])
            }
        }
    }

    @Test("Dithered artwork averages across zoom tiers without picking up neighboring atlas slots")
    func zoomFiltering() throws {
        let game = Game(seed: 17)
        let farm = try #require(game.city.world.buildings.values.first { $0.kind == .farm })
        let base = try Tiles.defaultTiles.get()
        let image = try #require(base["farm0"]).image
        let checkerboard = (0..<image.height).flatMap { y in
            (0..<image.width).map { x -> SIMD4<UInt8> in
                let value: UInt8 = (x + y).isMultiple(of: 2) ? 0 : 255
                return SIMD4(value, value, value, 255)
            }
        }
        let rgba = checkerboard.withUnsafeBytes { Data($0) }
        let renderer = try MapRenderer(tiles: DitheredFarmTiles(base: base, farm: TileSprite(image: image, rgba: rgba)))

        for (zoom, backingScale) in [(8, 1), (6, 1), (4, 1), (2, 1), (4, 2), (2, 2), (1, 2)] {
            game.camera.scale = CGFloat(zoom)
            game.camera.size = CGSize(width: 4 * zoom, height: 4 * zoom)
            let shift = 0.25 / CGFloat(zoom * backingScale)
            game.camera.center = CGPoint(x: CGFloat(farm.origin.x + 2) + shift, y: CGFloat(farm.origin.y + 2) + shift)
            let frame = try MapPixels(game, scale: backingScale, renderer: renderer)
            // Black and white average to 188 in sRGB after averaging in linear light.
            for y in 0..<frame.height {
                for x in 0..<frame.width where frame[x, y] != SIMD4(188, 188, 188, 255) {
                    Issue.record("Dithered pixel at (\(x), \(y)) is \(frame[x, y]) at zoom \(zoom), scale \(backingScale)")
                    return
                }
            }
        }
    }

    @Test("Housing occupancy tints every tile of a residence and leaves other sites clear")
    func housingOccupancy() throws {
        let atlas = try MapAtlas(device: #require(MTLCreateSystemDefaultDevice()), tiles: Tiles.defaultTiles.get())
        var city = Simulation(seed: 17)
        city.world = World()
        let homes: [(Position, Int, MapColor)] = [
            (Position(20, 20), 49, .green),
            (Position(24, 20), 50, .orange),
            (Position(28, 20), 51, .red),
        ]
        let farm = Position(33, 20)
        for (origin, population, _) in homes {
            var home = Building(.residenceLL, at: origin)
            home.population = population
            city.world.install(home)
        }
        city.world.install(Building(.farm, at: farm))
        let cells = try atlas.cells(for: city, layer: .housing)
        for (origin, _, color) in homes {
            for point in origin.square(side: 3) {
                #expect(cells[point.y * Simulation.worldSide + point.x].tint == color.rgba)
            }
        }
        #expect(cells[farm.y * Simulation.worldSide + farm.x].tint == .zero)
    }

    @Test("The map stamps all 16 crop stages across the full farm footprint")
    func farmSeasons() throws {
        var city = Simulation(seed: 17, speed: .fast)
        let origin = try #require(World.positions.first { (try? city.preview(.farm, at: $0)) != nil })
        var farm = Building(.farm, at: origin)
        let atlas = try MapAtlas(device: #require(MTLCreateSystemDefaultDevice()), tiles: Tiles.defaultTiles.get())
        farm.previousActivity = 200
        #expect(MapArtwork(city: city).tile(for: farm) == "farm0")
        farm.previousActivity = 201
        let first = MapArtwork(city: city).tile(for: farm)
        var stages = Set<String>()
        for _ in 0..<16 {
            let sprite = MapArtwork(city: city).tile(for: farm)
            stages.insert(sprite)
            var display = city
            display.world.install(farm)
            let cells = try atlas.cells(for: display, layer: .normal)
            let texel = try atlas.origin(sprite)
            #expect(cells[origin.y * Simulation.worldSide + origin.x].texel == texel)
            let farCorner = (origin.y + 3) * Simulation.worldSide + origin.x + 3
            #expect(cells[farCorner].texel == texel &+ SIMD2(48, 48))
            city.advance(by: .milliseconds(250))
        }
        #expect(stages == Set((1...16).map { "farm\($0)" }))
        #expect(MapArtwork(city: city).tile(for: farm) == first)
    }

    @Test("Road artwork branches only at paved loading entrances",
          arguments: [BuildingKind.oreMine, .coalMine, .coalPlant, .lightIndustry, .heavyIndustry, .recycling,
                      .landfill, .port])
    func loadingEntranceRoads(kind: BuildingKind) {
        var city = Simulation(seed: 17)
        city.world.install(Building(kind, at: Position(30, 30)))
        let offset = kind == .coalPlant ? 1 : 0
        let north = Building(.road, at: Position(30 + offset, 29))
        let west = Building(.road, at: Position(29, 30 + offset))
        let beforeNorth = Building(.road, at: Position(29 + offset, 29))
        let afterNorth = Building(.road, at: Position(31 + offset, 29))
        let beforeWest = Building(.road, at: Position(29, 29 + offset))
        let afterWest = Building(.road, at: Position(29, 31 + offset))
        for position in Set([north.origin, west.origin, beforeNorth.origin, afterNorth.origin,
                             beforeWest.origin, afterWest.origin]) {
            city.world.install(Building(.road, at: position))
        }
        let artwork = MapArtwork(city: city)
        #expect(artwork.tile(for: north) == "roadldr")
        #expect(artwork.tile(for: west) == "roadudr")
        #expect(artwork.tile(for: afterNorth) == "roadlr")
        #expect(artwork.tile(for: afterWest) == "roadud")
        if kind == .coalPlant {
            #expect(artwork.tile(for: beforeNorth) == "roadlr")
            #expect(artwork.tile(for: beforeWest) == "roadud")
        }
    }

    @Test("The river meets all four cells of the port's east quay without a grassy bank")
    func portQuay() {
        var city = Simulation(seed: 17)
        let port = Building(.port, at: Position(30, 30))
        for y in 28...35 {
            city.world[Position(34, y)].terrain = .river
        }
        let besideQuay = (30...33).map { Position(34, $0) }
        #expect(besideQuay.allSatisfy { Connections.waterTile(at: $0, in: city.world) == "waterud" })
        city.world.install(port)
        #expect(besideQuay.allSatisfy { Connections.waterTile(at: $0, in: city.world) == "waterlud" })
        #expect(Connections.waterTile(at: Position(34, 29), in: city.world) == "waterud")
        #expect(Connections.waterTile(at: Position(34, 34), in: city.world) == "waterud")
    }

    @Test("Artwork uses inventory and output bands and freezes its active clock during pause")
    func spriteStates() {
        var city = Simulation(seed: 17)
        var market = Building(.market, at: Position(20, 20))
        #expect(MapArtwork(city: city).tile(for: market) == "market-low")
        market.inventory.jobs = 0
        #expect(MapArtwork(city: city).tile(for: market) == "market-empty")
        market.inventory.food = 196_608
        #expect(MapArtwork(city: city).tile(for: market) == "market-full")

        var industry = Building(.heavyIndustry, at: Position(20, 20))
        #expect(MapArtwork(city: city).tile(for: industry) == "industryhc")
        industry.previousActivity = 81
        #expect(MapArtwork(city: city).tile(for: industry) == "industryhh1")
        city.advance(by: .milliseconds(350))
        #expect(MapArtwork(city: city).tile(for: industry) == "industryhh2")
        #expect(MapArtwork(city: city).fireTile == "fire2")
        city.clock.pause()
        city.advance(by: .seconds(10))
        #expect(MapArtwork(city: city).fireTile == "fire2")
    }

    @Test(
        "A31 · All 4,096 farm pixels agree with the source sprite at both backing scales", arguments: [1, 2])
    func sprite(scale: Int) throws {
        let game = Game(seed: 17)
        let farm = try #require(game.city.world.buildings.values.first { $0.kind == .farm })
        let tiles = try Tiles.defaultTiles.get()
        let source = try #require(tiles["farm0"])
        game.camera.size = CGSize(width: 64, height: 64)
        game.camera.scale = 16
        game.camera.center = CGPoint(x: farm.origin.x + 2, y: farm.origin.y + 2)
        let frame = try MapPixels(game, scale: scale)
        for y in 0..<frame.height {
            for x in 0..<frame.width {
                let offset = (y / scale * 64 + x / scale) * 4
                let expected = SIMD4(
                    source.rgba[offset], source.rgba[offset + 1], source.rgba[offset + 2], UInt8(255))
                if frame[x, y] != expected {
                    Issue.record("Incorrect sprite pixel at \(x), \(y)")
                    return
                }
            }
        }
    }

    @Test("All layers render on both surfaces without consuming power, time or random draws")
    func layers() throws {
        let game = Game(seed: 17)
        game.city.surveyCoal()
        game.camera.size = CGSize(width: 480, height: 320)
        let home = try #require(game.city.world.buildings.values.first { $0.kind == .residenceML })
        game.camera.center(on: home.origin)
        let normal = try MapPixels(game)[240, 160]
        for layer in Layer.allCases {
            game.show(layer)
            let before = game.city
            let frame = try MapPixels(game)
            let overview = try MapPixels(game, overview: true)
            let p = home.origin
            let cell = try #require(before.world.cell(at: p))
            let expected = layer.tint(before, at: p, cell: cell)?.rgba ?? SIMD4<UInt8>(255, 214, 10, 255)
            #expect(overview[3 * p.x + 1, 3 * p.y + 1] == expected)
            let pixel = frame[240, 160]
            if let tint = layer.tint(before, at: p, cell: cell)?.rgba {
                for channel in 0..<3 {
                    let blended = Float(normal[channel]) * 0.43 + Float(tint[channel]) * 0.57
                    #expect(abs(Float(pixel[channel]) - blended) <= 1)
                }
            } else {
                #expect(pixel == normal)
            }
            #expect(game.city == before)
        }
    }

    @Test("Transit capacity colors each link by its own limit and refreshes when the resource changes")
    func transitCapacityLayer() throws {
        let game = Game(seed: 17)
        game.city.world = World()
        game.camera.center(on: Position(80, 80))
        game.camera.size = CGSize(width: 64, height: 64)
        for (index, kind) in [BuildingKind.track, .road, .rail, .track].enumerated() {
            var link = Building(kind, at: Position(20 + index, 20))
            let capacity = try #require(kind.capacity)
            link.inventory.ore = [capacity.ore, capacity.ore * 3 / 4, capacity.ore / 2, 0][index]
            link.inventory.waste = capacity.waste / 2
            game.city.world.install(link)
        }
        let before = game.city
        let normal = try MapPixels(game, overview: true)
        game.show(.transitCapacity)
        let ore = try MapPixels(game, overview: true)
        game.transitResource = .waste
        let waste = try MapPixels(game, overview: true)
        for (index, color) in [MapColor.red, .orange, .green, .gray].enumerated() {
            let x = 3 * (20 + index) + 1
            #expect(ore[x, 61] == color.rgba)
            #expect(waste[x, 61] == MapColor.green.rgba)
        }
        #expect(ore[73, 61] == normal[73, 61])
        #expect(game.city == before)
    }

    @Test("Pointer and camera changes reuse cells while real edits and layer switches refresh them")
    func reuse() throws {
        let game = Game(seed: 17)
        let renderer = try MapRenderer.shared.get()
        #expect(MemoryLayout<MapCell>.stride == 16)
        #expect(MemoryLayout<MapUniforms>.stride == 96)
        let initial = try renderer.cellBuffer(for: game)
        game.camera.size = CGSize(width: 500, height: 400)
        game.camera.zoom(1.25)
        game.hover = Position(8, 9)
        game.beginInspection(at: Position(9, 9), anchor: .zero)
        #expect(try renderer.cellBuffer(for: game) === initial)
        game.show(.power)
        let power = try renderer.cellBuffer(for: game)
        #expect(power !== initial)
        game.city.surveyCoal()
        #expect(try renderer.cellBuffer(for: game) !== power)
    }

    @Test("A32 · The valid prefix is cyan and the first blocked cell red in the Metal pass")
    func route() throws {
        let game = Game(seed: 17)
        let p = try #require(
            World.positions.first { p in
                p.x > 10 && p.x < 90 && p.y > 10 && p.y < 90
                    && (try? game.city.preview(.market, at: p)) != nil
            })
        let blocked = Position(p.x + 1, p.y)
        try game.city.build(.water, at: blocked)
        game.choose(.build(.track))
        game.plan([p, blocked])
        game.camera.size = CGSize(width: 120, height: 120)
        game.camera.center(on: p)
        let frame = try MapPixels(game)
        #expect(frame[45, 60] == SIMD4<UInt8>(0, 255, 255, 255))
        #expect(frame[75, 60] == SIMD4<UInt8>(255, 0, 0, 255))
        game.cancelRoute()
        #expect(try MapPixels(game)[45, 60] != SIMD4<UInt8>(0, 255, 255, 255))
    }
}

extension MetalMapTests {
    @Test("The ghost blends the complete sprite into the terrain without altering the city")
    func ghost() throws {
        let game = Game(seed: 17)
        let origin = try #require(World.positions.first { (try? game.city.preview(.farm, at: $0)) != nil })
        let before = game.city
        game.camera.scale = 16
        game.camera.size = CGSize(width: 96, height: 96)
        game.camera.center = CGPoint(x: origin.x + 2, y: origin.y + 2)
        let ground = try MapPixels(game)
        game.choose(.build(.farm))
        game.hover = origin
        let frame = try MapPixels(game)
        let tiles = try Tiles.defaultTiles.get()
        let sprite = try #require(tiles[BuildingKind.farm.tile])
        #expect(frame[16, 16] == SIMD4<UInt8>(0, 255, 255, 255))
        #expect(frame[80, 80] == ground[80, 80])
        for y in 2..<62 {
            for x in 2..<62 {
                let pixel = frame[x + 16, y + 16]
                let base = ground[x + 16, y + 16]
                for channel in 0..<3 {
                    let artwork = sprite.rgba[(y * 64 + x) * 4 + channel]
                    let expected = Float(base[channel]) * 0.38 + Float(artwork) * 0.62
                    if abs(Float(pixel[channel]) - expected) > 1 {
                        Issue.record("Incorrect ghost pixel at \(x), \(y)")
                        return
                    }
                }
            }
        }
        #expect(game.city == before)
        try game.city.build(.farm, at: origin)
        #expect(try MapPixels(game)[16, 16] == SIMD4<UInt8>(255, 0, 0, 255))
    }
}

extension MetalMapTests {
    #if DEBUG
    @Test("The bundled Development tile set falls back and can render after switching")
    func developmentTileSet() throws {
        let directory = try #require(Bundle.main.url(forResource: "DevelopmentTiles", withExtension: nil))
        let defaults = try Tiles.defaultTiles.get()
        let development = try Tiles.forChoice(.development).get()
        let overrides = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".png") }
        for name in Tiles.sizes.keys {
            let sprite = try #require(development[name])
            if !overrides.contains(name + ".png") {
                #expect(sprite.rgba == defaults[name]?.rgba)
            }
        }

        let game = Game(seed: 17)
        game.camera.size = CGSize(width: 360, height: 240)
        let original = try MapPixels(game)
        game.chooseTileSet(.development)
        #expect(game.tileSetChoice == .development)
        let alternate = try MapPixels(game)
        if overrides.isEmpty {
            #expect(try original.image().dataProvider?.data == alternate.image().dataProvider?.data)
        }
        game.chooseTileSet(.defaultTiles)
        #expect(game.tileSetChoice == .defaultTiles)
    }
    #else
    @Test("Release uses Default when a Debug tile set was previously selected")
    func developmentTileSet() throws {
        let domain = "LinCity.TileSetTests.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: domain))
        defer { preferences.removePersistentDomain(forName: domain) }
        preferences.set("Development", forKey: "TileSetChoice")

        let game = Game(seed: 17)
        game.restoreTileSetPreference(from: preferences)
        #expect(game.tileSetChoice == .defaultTiles)
        #expect(TileSetChoice.allCases == [.defaultTiles, .classic])
    }
    #endif
}

extension MetalMapTests {
    @Test("Market inspection shows the exact range and tints eligible building footprints")
    func marketCoverage() throws {
        let game = Game(seed: 17)
        var city = Simulation(seed: 17, start: .bareBoard)
        let market = Position(50, 50)
        city.world.install(Building(.market, at: market))
        city.world.install(Building(.farm, at: Position(59, 55)))
        city.world.install(Building(.residenceLL, at: Position(40, 45)))
        city.world.install(Building(.park, at: Position(52, 45)))
        game.city = city
        game.camera.center(on: market)
        game.camera.size = CGSize(width: 550, height: 510)
        game.camera.scale = 20

        let normal = try MapPixels(game)
        game.beginInspection(at: Position(51, 51), anchor: .zero)
        let coverage = try MapPixels(game)

        func check(_ site: Position, opacity: Float) {
            let pixel = game.camera.rect(site)
            let x = Int(pixel.midX)
            let y = Int(pixel.midY)
            let before = normal[x, y]
            let after = coverage[x, y]
            let red = SIMD3<Float>(255, 0.19 * 255, 0.16 * 255)
            for channel in 0..<3 {
                let expected = Float(before[channel]) * (1 - opacity) + red[channel] * opacity
                #expect(abs(Float(after[channel]) - expected) < 1.5)
            }
        }

        check(Position(41, 41), opacity: 0.18)
        check(Position(40, 41), opacity: 0)
        check(Position(52, 45), opacity: 0.18)
        check(Position(41, 46), opacity: 0.18)
        // A client's east side still highlights if its origin is on the last column in range.
        check(Position(59, 56), opacity: 1 - (1 - 0.18) * (1 - 0.36))
        check(Position(60, 56), opacity: 0.36)
        Attachment.record(try coverage.image(), named: "MarketCoverage.png")
        game.inspection = nil
        let released = try MapPixels(game)
        #expect(try released.image().dataProvider?.data == normal.image().dataProvider?.data)
    }
}

extension MetalMapTests {
    @Test("Service inspection outlines the simulation range and highlights only eligible clients",
          arguments: [BuildingKind.fireStation, .healthCentre, .cricketPitch])
    func serviceCoverage(_ kind: BuildingKind) throws {
        let game = Game(seed: 17)
        var city = Simulation(seed: 17, start: .bareBoard)
        let source = Position(50, 50)
        let house = Position(55, 54)
        let farm = Position(55, 44)
        let powerLine = Position(54, 50)
        city.world.install(Building(kind, at: source))
        city.world.install(Building(.residenceLL, at: house))
        city.world.install(Building(.farm, at: farm))
        city.world.install(Building(.powerLine, at: powerLine))
        game.city = city
        game.camera.center(on: source)
        game.camera.size = CGSize(width: 550, height: 510)
        game.camera.scale = 12
        let radius = try #require(kind.serviceCoverageRadius)

        let normal = try MapPixels(game)
        game.beginInspection(at: Position(51, 51), anchor: .zero)
        let inspected = try MapPixels(game)

        func check(_ site: Position, opacity: Float) {
            let pixel = game.camera.rect(site)
            let x = Int(pixel.midX)
            let y = Int(pixel.midY)
            let before = normal[x, y]
            let after = inspected[x, y]
            let red = SIMD3<Float>(255, 0.19 * 255, 0.16 * 255)
            for channel in 0..<3 {
                let expected = Float(before[channel]) * (1 - opacity) + red[channel] * opacity
                #expect(abs(Float(after[channel]) - expected) < 1.5)
            }
        }

        let stronger = Float(1 - (1 - 0.18) * (1 - 0.36))
        check(Position(50 - radius, 50), opacity: 0.18)
        check(Position(50 + radius - 1, 50), opacity: 0.18)
        check(Position(50 + radius, 50), opacity: 0)
        check(house, opacity: stronger)
        check(farm, opacity: kind == .fireStation ? stronger : 0.18)
        check(powerLine, opacity: 0.18)
    }
}

extension MetalMapTests {
    @Test("Power inspection distinguishes local users from customers that need a substation",
          arguments: [BuildingKind.windmill, .substation], [0, 450_000])
    func powerCoverage(_ kind: BuildingKind, _ technology: Int) throws {
        let game = Game(seed: 17)
        var city = Simulation(seed: 17, start: .bareBoard)
        let source = Position(50, 50)
        let house = Position(54, 52)
        let mill = Position(55, 46)
        let industry = Position(56, 56)
        let farm = Position(42, 46)
        let market = Position(45, 54)
        var provider = Building(kind, at: source, technology: technology)
        provider.generation = 400
        city.world.install(provider)
        for (kind, origin) in [(BuildingKind.residenceLL, house), (.mill, mill), (.lightIndustry, industry),
                               (.farm, farm), (.market, market)] {
            city.world.install(Building(kind, at: origin))
        }
        if kind == .windmill {
            let line = Position(49, 50)
            city.world.install(Building(.powerLine, at: line))
            city.power = PowerNetwork(world: city.world)
            #expect(city.power.grid(at: line)?.pendingGeneration == (technology == 0 ? 0 : 400))
            city.power.settle(overlayActive: false)
            let suppliesHome = city.requestPower(20, at: house)
            let suppliesIndustry = city.requestPower(20, at: industry, excludingWindmills: true)
            #expect(suppliesHome)
            #expect(!suppliesIndustry)
        }

        game.city = city
        game.camera.center(on: source)
        game.camera.size = CGSize(width: 520, height: 480)
        game.camera.scale = 20
        let normal = try MapPixels(game)
        game.beginInspection(at: Position(51, 51), anchor: .zero)
        let inspected = try MapPixels(game)

        func check(_ site: Position, opacity: Float) {
            let rect = game.camera.rect(site)
            let x = Int(rect.midX)
            let y = Int(rect.midY)
            let before = normal[x, y]
            let after = inspected[x, y]
            let red = SIMD3<Float>(255, 0.19 * 255, 0.16 * 255)
            for channel in 0..<3 {
                let expected = Float(before[channel]) * (1 - opacity) + red[channel] * opacity
                #expect(abs(Float(after[channel]) - expected) < 1.5)
            }
        }

        let stronger = Float(1 - (1 - 0.18) * (1 - 0.36))
        check(house, opacity: stronger)
        check(farm, opacity: stronger)
        check(mill, opacity: stronger)
        check(industry, opacity: kind == .substation ? stronger : 0.18)
        check(market, opacity: 0.18)
        check(Position(59, 50), opacity: 0.18)
        check(Position(60, 50), opacity: 0)
    }
}
