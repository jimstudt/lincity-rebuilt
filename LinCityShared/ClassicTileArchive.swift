import Foundation

/// The Classic release is a small, uncompressed ustar archive produced by the tile converter.
nonisolated enum ClassicTileArchive {
    static let downloadURL = URL(string: "https://github.com/jimstudt/lincity-rebuilt/releases/download/original-lincity-1.12.0/Classic.tar")!
    private static let maximumSize = 8 * 1024 * 1024
    private static let blockSize = 512

    enum Failure: LocalizedError {
        case notInstalled, serverResponse, tooLarge, invalidArchive

        var errorDescription: String? {
            switch self {
            case .notInstalled: "Classic tiles aren't installed."
            case .serverResponse: "The Classic tile server didn't return a download."
            case .tooLarge: "The Classic tile download is too large."
            case .invalidArchive: "The Classic tile archive is incomplete or invalid."
            }
        }
    }

    @concurrent
    static func download(into parent: URL) async throws -> URL {
        let request = URLRequest(url: downloadURL, timeoutInterval: 30)
        let (file, response) = try await URLSession.shared.download(for: request)
        let files = FileManager.default
        defer { try? files.removeItem(at: file) }
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw Failure.serverResponse
        }
        guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumSize else {
            throw Failure.tooLarge
        }
        try Task.checkCancellation()
        let staging = parent.appending(path: ".Classic-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try files.createDirectory(at: staging, withIntermediateDirectories: true)
            try extract(Data(contentsOf: file), into: staging)
            try Task.checkCancellation()
            return staging
        } catch {
            try? files.removeItem(at: staging)
            throw error
        }
    }

    static func extract(_ data: Data, into directory: URL) throws {
        guard data.count <= maximumSize, data.count.isMultiple(of: blockSize) else { throw Failure.invalidArchive }
        let files = FileManager.default
        var offset = 0
        var paths: Set<String> = []
        while offset + blockSize <= data.count {
            try Task.checkCancellation()
            let header = data[offset ..< offset + blockSize]
            if header.allSatisfy({ $0 == 0 }) {
                guard data.count - offset >= 2 * blockSize,
                    data[offset...].allSatisfy({ $0 == 0 }), paths.contains("classic")
                else { throw Failure.invalidArchive }
                return
            }

            let entry = try Entry(header)
            let start = offset + blockSize
            guard entry.size <= data.count - start,
                paths.insert(entry.path.lowercased()).inserted
            else { throw Failure.invalidArchive }
            offset = start + (entry.size + blockSize - 1) / blockSize * blockSize
            guard offset <= data.count else { throw Failure.invalidArchive }

            guard !entry.components.isEmpty else { continue }
            let destination = entry.components.reduce(directory) { $0.appending(path: $1) }
            let parent = entry.isDirectory ? destination : destination.deletingLastPathComponent()
            try files.createDirectory(at: parent, withIntermediateDirectories: true)
            if !entry.isDirectory {
                try data[start ..< start + entry.size].write(to: destination, options: .withoutOverwriting)
            }
        }
        throw Failure.invalidArchive
    }

    private struct Entry {
        let path: String
        let components: [String]
        let size: Int
        let isDirectory: Bool

        init(_ header: Data.SubSequence) throws {
            let bytes = Array(header)
            let checksum = bytes.prefix(148).reduce(0) { $0 + Int($1) }
                + 8 * 32 + bytes.dropFirst(156).reduce(0) { $0 + Int($1) }
            guard bytes[257..<263].elementsEqual("ustar\0".utf8), bytes[345..<500].allSatisfy({ $0 == 0 }),
                Self.octal(bytes[148..<156]) == checksum, let size = Self.octal(bytes[124..<136])
            else { throw Failure.invalidArchive }

            let isDirectory = bytes[156] == 53 // ustar type '5'
            guard isDirectory ? size == 0 : (bytes[156] == 0 || bytes[156] == 48) else {
                throw Failure.invalidArchive
            }
            var name = String(decoding: bytes.prefix(100).prefix { $0 != 0 }, as: UTF8.self)
            if isDirectory && name.hasSuffix("/") { name.removeLast() }
            let parts = name.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.first == "Classic", parts.count > 1 || isDirectory,
                parts.allSatisfy({ part in
                    !part.isEmpty && part != "." && part != ".."
                        && part.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0)
                            || (48...57).contains($0) || $0 == 45 || $0 == 46 || $0 == 95 }
                })
            else { throw Failure.invalidArchive }
            path = name
            components = parts.dropFirst().map(String.init)
            self.size = size
            self.isDirectory = isDirectory
        }

        private static func octal(_ bytes: ArraySlice<UInt8>) -> Int? {
            Int(String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces.union(.controlCharacters)),
                radix: 8).flatMap { $0 >= 0 ? $0 : nil }
        }
    }
}
