import Foundation
import Testing

@testable import LinCity

struct ClassicTileArchiveTests {
    @Test func extractsTilesAndOriginalSources() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let pixels = Data([10, 20, 30])
        let source = "source/lincity-1.12.0/icons/green.csi"
        let archive = entry("Classic/", type: "5")
            + entry("Classic/green.png", contents: pixels)
            + entry("Classic/\(source)", contents: pixels)
            + Data(count: 1024)
        try ClassicTileArchive.extract(archive, into: directory)
        #expect(try Data(contentsOf: directory.appending(path: "green.png")) == pixels)
        #expect(try Data(contentsOf: directory.appending(path: source)) == pixels)
    }

    @Test(arguments: ["Classic/../escape.png", "/Classic/green.png", "Classic/link.png"])
    func rejectsPathsOutsideClassicAndLinks(path: String) throws {
        let parent = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: parent) }
        let directory = parent.appending(path: "tiles")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let archive = entry("Classic/", type: "5") + entry(path, type: path.hasSuffix("link.png") ? "2" : "0")
            + Data(count: 1024)
        #expect(throws: ClassicTileArchive.Failure.invalidArchive) {
            try ClassicTileArchive.extract(archive, into: directory)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: parent.path) == ["tiles"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    private func temporaryDirectory() throws -> URL {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }

    private func entry(_ name: String, type: Character = "0", contents: Data = Data()) -> Data {
        var header = Data(count: 512)
        header.replaceSubrange(0..<name.utf8.count, with: name.utf8)
        header.replaceSubrange(124..<136, with: String(format: "%011o", contents.count).utf8 + [0])
        header.replaceSubrange(148..<156, with: Array(repeating: 32, count: 8))
        header[156] = type.asciiValue!
        header.replaceSubrange(257..<263, with: "ustar\0".utf8)
        let checksum = header.reduce(0) { $0 + Int($1) }
        header.replaceSubrange(148..<156, with: String(format: "%06o", checksum).utf8 + [0, 32])
        return header + contents + Data(count: (512 - contents.count % 512) % 512)
    }
}
