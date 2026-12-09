import CitySimulation
import Foundation
import Metal

/// The Metal shader uses the same 16-byte layout. Each cell addresses its own 16×16
/// portion of a sprite, even when the building origin is outside the viewport.
struct MapCell {
    var texel: SIMD2<UInt16>
    /// One-based world index of the building origin. Zero means no building.
    var buildingOrigin: UInt16 = 0
    var terrain: UInt8 = 1
    var route: UInt8 = 0
    var tint = SIMD4<UInt8>.zero
    /// RGB is the overview color. The fourth byte records inspection coverage eligibility.
    var overview = SIMD4<UInt8>(71, 133, 79, 0)
}

private struct CoverageClients: OptionSet {
    let rawValue: UInt8

    static let market = Self(rawValue: 1)
    static let fire = Self(rawValue: 2)
    static let housing = Self(rawValue: 4)
    static let localPower = Self(rawValue: 8)
    static let industrialPower = Self(rawValue: 16)
}

struct MapAtlas {
    private static let levelCount = 4
    private static let grass = "green"
    private static let repeatingTerrain: Set<String> = [grass, "waterlurd"]
    // Leave one padding texel at the coarsest level for bilinear sampling.
    private static let border = 1 << (levelCount - 1)

    let texture: MTLTexture
    private let origins: [String: SIMD2<UInt16>]

    init(device: MTLDevice, tiles: any TileSet) throws {
        let sizes = Tiles.sizes.sorted(by: { $0.key < $1.key })
        guard let grass = tiles[Self.grass] else { throw TileSetError.missingTile(Self.grass) }
        guard grass.rgba.count == Tiles.cellSide * Tiles.cellSide * 4 else {
            throw MapRenderError.invalidSprite(Self.grass)
        }
        let grassPixels = Self.pixels(in: grass.rgba)
        let border = Self.border
        let slot = 4 * Tiles.cellSide + 2 * border
        let columns = 16
        let rows = (sizes.count + columns - 1) / columns
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: columns * slot, height: rows * slot, mipmapped: true)
        descriptor.mipmapLevelCount = Self.levelCount
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw MapRenderError.allocation
        }
        texture.label = "LinCity sprite atlas"
        var origins: [String: SIMD2<UInt16>] = [:]
        for (index, (name, side)) in sizes.enumerated() {
            guard let sprite = tiles[name] else { throw TileSetError.missingTile(name) }
            let width = sprite.image.width
            let height = sprite.image.height
            guard width == side, height == side else {
                throw TileSetError.wrongSize(name, expected: side, width: width, height: height)
            }
            guard sprite.rgba.count == side * side * 4 else { throw MapRenderError.invalidSprite(name) }
            let x = index % columns * slot
            let y = index / columns * slot
            origins[name] = SIMD2(UInt16(x + border), UInt16(y + border))
            let hasGrassBackground = name.hasPrefix("powerl") || name.hasPrefix("substation-")
                || name.hasPrefix("oremine")
                || name == BuildingKind.park.tile || name == BuildingKind.solarPlant.tile || name == "shanty"
            Self.upload(
                sprite.rgba, side: side, x: x, y: y, wraps: Self.repeatingTerrain.contains(name),
                grass: hasGrassBackground ? grassPixels : [], to: texture)
        }
        self.texture = texture
        self.origins = origins
    }

    private static let linearChannel: [Float] = (0...255).map { byte in
        let value = Float(byte) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func sRGBByte(_ linear: Float) -> UInt8 {
        let value = linear <= 0.0031308 ? linear * 12.92 : 1.055 * pow(linear, 1 / 2.4) - 0.055
        return UInt8(clamping: Int((value * 255).rounded()))
    }

    private static func pixels(in rgba: Data) -> [SIMD4<UInt8>] {
        rgba.withUnsafeBytes { bytes in
            (0..<(bytes.count / 4)).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: SIMD4<UInt8>.self) }
        }
    }

    private static func upload(
        _ rgba: Data, side: Int, x: Int, y: Int, wraps: Bool, grass: [SIMD4<UInt8>], to texture: MTLTexture
    ) {
        var pixels = Self.pixels(in: rgba)
        let cell = Tiles.cellSide
        if !grass.isEmpty {
            // The atlas alpha channel masks the terrain tint. Match the repeated grass texture
            // at the same cell coordinate, including on multi-cell sprites.
            for index in pixels.indices {
                let grassIndex = (index / side % cell) * cell + index % side % cell
                if pixels[index] == grass[grassIndex] { pixels[index].w = 0 }
            }
        }
        var linear = pixels.map {
            SIMD4(linearChannel[Int($0.x)], linearChannel[Int($0.y)], linearChannel[Int($0.z)], Float($0.w))
        }

        var levelSide = side
        for level in 0..<texture.mipmapLevelCount {
            if level > 0 {
                let previousSide = levelSide
                levelSide /= 2
                var downsampled: [SIMD4<Float>] = []
                downsampled.reserveCapacity(levelSide * levelSide)
                for row in 0..<levelSide {
                    for column in 0..<levelSide {
                        let top = 2 * (row * previousSide + column)
                        let bottom = top + previousSide
                        let sum = linear[top] + linear[top + 1] + linear[bottom] + linear[bottom + 1]
                        downsampled.append(sum * 0.25)
                    }
                }
                // Keep the intermediate levels in linear light until encoding for upload.
                linear = downsampled
                pixels = linear.map {
                    SIMD4(sRGBByte($0.x), sRGBByte($0.y), sRGBByte($0.z), UInt8($0.w.rounded()))
                }
            }

            let padding = border >> level
            let width = levelSide + 2 * padding
            var padded: [SIMD4<UInt8>] = []
            padded.reserveCapacity(width * width)
            for row in -padding..<(levelSide + padding) {
                let sourceRow = wraps ? (row + levelSide) % levelSide : min(max(row, 0), levelSide - 1)
                let start = sourceRow * levelSide
                let end = start + levelSide
                if wraps {
                    padded.append(contentsOf: pixels[(end - padding)..<end])
                    padded.append(contentsOf: pixels[start..<end])
                    padded.append(contentsOf: pixels[start..<(start + padding)])
                } else {
                    padded.append(contentsOf: repeatElement(pixels[start], count: padding))
                    padded.append(contentsOf: pixels[start..<end])
                    padded.append(contentsOf: repeatElement(pixels[end - 1], count: padding))
                }
            }
            padded.withUnsafeBytes { bytes in
                texture.replace(
                    region: MTLRegionMake2D(x >> level, y >> level, width, width), mipmapLevel: level,
                    withBytes: bytes.baseAddress!, bytesPerRow: width * 4)
            }
        }
    }

    func origin(_ name: String) throws -> SIMD2<UInt16> {
        guard let origin = origins[name] else { throw TileSetError.missingTile(name) }
        return origin
    }

    func cells(for city: Simulation, layer: Layer, transitResource: Commodity = .ore) throws -> [MapCell] {
        let world = city.world
        let artwork = MapArtwork(city: city)
        let side = Simulation.worldSide
        let grass = try origin(Self.grass)
        var cells = Array(repeating: MapCell(texel: grass), count: side * side)

        func stamp(_ sprite: String, at p: Position, width: Int, color: SIMD3<UInt8>, clients: CoverageClients) throws {
            let base = try origin(sprite)
            let pixels = Tiles.cellSide
            let buildingOrigin = UInt16(p.y * side + p.x + 1)
            for y in 0..<width {
                for x in 0..<width {
                    let index = (p.y + y) * side + p.x + x
                    cells[index].texel = base &+ SIMD2(UInt16(pixels * x), UInt16(pixels * y))
                    cells[index].terrain = 0
                    cells[index].buildingOrigin = buildingOrigin
                    cells[index].overview = SIMD4(color.x, color.y, color.z, clients.rawValue)
                }
            }
        }

        for building in world.buildings.values {
            let kind = building.kind
            var clients: CoverageClients = []
            if kind.usesNearbyMarket { clients.insert(.market) }
            if kind.rules.firePercent > 0 { clients.insert(.fire) }
            if kind.isResidence { clients.insert(.housing) }
            switch kind.minimumPowerAccess {
            case .localOnly: clients.insert(.localPower)
            case .industrial: clients.insert(.industrialPower)
            case .unavailable: break
            }
            try stamp(
                artwork.tile(for: building), at: building.origin, width: kind.rules.side,
                color: kind.isTransport ? SIMD3(162, 132, 94) : SIMD3(255, 214, 10),
                clients: clients)
        }
        for p in world.shanties {
            try stamp("shanty", at: p, width: 2, color: SIMD3(128, 128, 128), clients: [.market, .fire])
        }
        for p in World.positions {
            guard let cell = world.cell(at: p) else { continue }
            let index = p.y * side + p.x
            switch cell.terrain {
            case .grass, .shanty: break
            case .water, .river:
                cells[index].texel = try origin(Connections.waterTile(at: p, in: world))
                cells[index].overview = SIMD4(10, 132, 255, 0)
            case .fire:
                cells[index].texel = try origin(artwork.fireTile)
                cells[index].overview = SIMD4(255, 69, 58, 0)
            case .burnt:
                cells[index].texel = try origin(artwork.recoveryTile(at: p))
                cells[index].overview = SIMD4(128, 128, 128, 0)
            }
            if let tint = layer.tint(city, at: p, cell: cell, transitResource: transitResource) {
                cells[index].tint = tint.rgba
            }
        }
        if let route = city.routePreview {
            for segment in route.segments {
                cells[segment.position.y * side + segment.position.x].route = 1
            }
            if let p = route.blockedPosition, p.isOnMap { cells[p.y * side + p.x].route = 2 }
        }
        return cells
    }
}

/// Coordinates are in game cells. Only these constants change during camera and pointer movement.
struct MapUniforms {
    var viewport: SIMD4<Float>
    var selected = SIMD4<Float>.zero
    var preview = SIMD4<Float>.zero
    var ghost = SIMD4<UInt32>.zero
    var coverageArea = SIMD4<Float>.zero
    var cellSize: Float
    var grid: UInt32
    var overview: UInt32
    var worldSide = UInt32(Simulation.worldSide)

    init(game: Game, overview: Bool, atlas: MapAtlas) throws {
        let frame = game.camera.viewport
        viewport = SIMD4(Float(frame.minX), Float(frame.minY), Float(frame.width), Float(frame.height))
        cellSize = Float(game.camera.cellSize)
        grid = cellSize >= 18 && game.previewTool != .inspect ? 1 : 0
        self.overview = overview ? 1 : 0
        guard !overview else { return }

        func footprint(_ p: Position, side: Int, valid: Bool) -> SIMD4<Float> {
            SIMD4(Float(p.x), Float(p.y), Float(side), valid ? 1 : -1)
        }
        let city = game.city
        if let p = game.inspection?.point {
            let building = city.world.building(at: p)
            selected = footprint(building?.origin ?? p, side: building?.kind.rules.side ?? 1, valid: true)
            if let building {
                let kind = building.kind
                if kind == .market || kind.isProvider {
                    let radius = Position.localRangeRadius
                    let clients: CoverageClients
                    switch kind {
                    case .market: clients = .market
                    case .substation: clients = [.localPower, .industrialPower]
                    default: clients = .localPower
                    }
                    coverageArea = SIMD4(
                        Float(building.origin.x - radius), Float(building.origin.y - radius),
                        Float(2 * radius + 1), Float(clients.rawValue))
                } else if let radius = kind.serviceCoverageRadius {
                    let clients: CoverageClients = kind == .fireStation ? .fire : .housing
                    coverageArea = SIMD4(
                        Float(building.origin.x - radius), Float(building.origin.y - radius),
                        Float(2 * radius), Float(clients.rawValue))
                }
            }
        }
        guard city.routePreview == nil, game.demolitionPreview == nil, let p = game.previewPosition else { return }
        switch game.previewTool {
        case .inspect: break
        case .build(let kind):
            let texel = try atlas.origin(kind.constructionTile(at: city.technology.level))
            ghost = SIMD4(UInt32(texel.x), UInt32(texel.y), 1, 0)
            preview = footprint(p, side: kind.rules.side, valid: (try? city.preview(kind, at: p)) != nil)
        case .demolish:
            if let building = city.world.building(at: p) {
                preview = footprint(building.origin, side: building.kind.rules.side, valid: false)
            } else if let plan = try? city.previewDemolition(at: p), let origin = plan.footprint.first {
                preview = footprint(origin, side: plan.footprint.count == 4 ? 2 : 1, valid: false)
            }
        }
    }
}
