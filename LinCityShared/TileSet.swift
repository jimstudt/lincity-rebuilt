import CitySimulation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

protocol TileSet {
    subscript(_ name: String) -> TileSprite? { get }
}

struct TileSprite {
    let image: CGImage
    /// Top-to-bottom, premultiplied sRGB RGBA8 for the Metal atlas.
    let rgba: Data
}

enum TileSetError: LocalizedError {
    case missingBundledSet
    case missingTile(String)
    case unreadablePNG(String)
    case wrongSize(String, expected: Int, width: Int, height: Int)

    var errorDescription: String? {
        switch self {
        case .missingBundledSet:
            "The app is missing its bundled tile set."
        case .missingTile(let name):
            "The tile set is missing \(name).png."
        case .unreadablePNG(let name):
            "The tile set could not read \(name).png."
        case .wrongSize(let name, let expected, let width, let height):
            "\(name).png must be \(expected) × \(expected) pixels. It is \(width) × \(height)."
        }
    }
}

/// A tile set is a folder of opaque, square PNGs, named exactly as in `Tiles.sizes`.
/// One map cell is 16 × 16 pixels. Missing files can come from a fallback folder.
/// Each selected PNG is decoded and cached once.
struct PNGTileSet: TileSet {
    private let sprites: [String: TileSprite]

    init(directory: URL, fallbackDirectory: URL? = nil) throws {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let files = FileManager.default
        var sprites: [String: TileSprite] = [:]
        for (name, side) in Tiles.sizes.sorted(by: { $0.key < $1.key }) {
            let filename = name + ".png"
            let primary = directory.appendingPathComponent(filename)
            let url: URL
            if files.fileExists(atPath: primary.path) {
                url = primary
            } else if let fallback = fallbackDirectory?.appendingPathComponent(filename),
                files.fileExists(atPath: fallback.path)
            {
                url = fallback
            } else {
                throw TileSetError.missingTile(name)
            }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                CGImageSourceGetType(source) == UTType.png.identifier as CFString,
                CGImageSourceGetStatus(source) == .statusComplete,
                let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                let width = properties[kCGImagePropertyPixelWidth] as? Int,
                let height = properties[kCGImagePropertyPixelHeight] as? Int
            else { throw TileSetError.unreadablePNG(name) }
            guard width == side, height == side else {
                throw TileSetError.wrongSize(name, expected: side, width: width, height: height)
            }
            guard let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
                let context = CGContext(
                    data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: sRGB, bitmapInfo: bitmapInfo),
                let pixels = context.data
            else { throw TileSetError.unreadablePNG(name) }
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            sprites[name] = TileSprite(image: image, rgba: Data(bytes: pixels, count: side * side * 4))
        }
        self.sprites = sprites
    }

    subscript(_ name: String) -> TileSprite? { sprites[name] }
}

enum TileSetChoice: String, CaseIterable {
    case defaultTiles = "Default"
    #if DEBUG
    case development = "Development"
    #endif
    case classic = "Classic"
}

enum Tiles {
    static var classic: PNGTileSet?
    private static let resourceURL = Bundle.main.resourceURL
    static let defaultTiles: Result<any TileSet, Error> = Result {
        guard let resourceURL else { throw TileSetError.missingBundledSet }
        return try PNGTileSet(directory: resourceURL.appending(path: "DefaultTiles", directoryHint: .isDirectory))
    }
    #if DEBUG
    private static let developmentTiles: Result<any TileSet, Error> = Result {
        guard let resourceURL else { throw TileSetError.missingBundledSet }
        return try PNGTileSet(
            directory: resourceURL.appending(path: "DevelopmentTiles", directoryHint: .isDirectory),
            fallbackDirectory: resourceURL.appending(path: "DefaultTiles", directoryHint: .isDirectory))
    }
    #endif

    static func forChoice(_ choice: TileSetChoice) -> Result<any TileSet, Error> {
        switch choice {
        case .defaultTiles: defaultTiles
        #if DEBUG
        case .development: developmentTiles
        #endif
        case .classic: classic.map { .success($0) } ?? .failure(ClassicTileArchive.Failure.notInstalled)
        }
    }

    static let cellSide = 16
    /// Names and pixel sizes for map tiles, their variants, and construction icons.
    static let sizes: [String: Int] = {
        var footprints = ["green": 1, "shanty": 2]
        for kind in BuildingKind.allCases { footprints[kind.tile] = kind.rules.side }
        for (kind, names) in MapArtwork.buildingVariants {
            for name in names { footprints[name] = kind.rules.side }
        }
        for kind in BuildingKind.allCases where kind.isTransport {
            for suffix in Connections.transport { footprints[kind.rawValue + suffix] = 1 }
        }
        for suffix in Connections.power {
            footprints["powerl" + suffix + "l"] = 1
            footprints["powerl" + suffix + "d"] = 1
        }
        for suffix in Connections.water { footprints["water" + suffix] = 1 }
        for name in MapArtwork.numbered("fire", 1...5) + MapArtwork.numbered("firedone", 1...4) {
            footprints[name] = 1
        }
        return footprints.mapValues { $0 * cellSide }
    }()
}
