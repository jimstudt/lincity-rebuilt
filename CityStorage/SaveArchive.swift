import CryptoKit
import Foundation

/// Only the owning library actor mutates the archive. Each file is immutable after its first write.
struct SaveArchive {
    let directory: URL
    private(set) var revisions: [UUID: CityRevision] = [:]
    private(set) var heads: Set<UUID> = []
    private(set) var pending: [UUID] = []
    private(set) var files: [UUID: UUID] = [:]
    private(set) var warnings: [String] = []

    init(root: URL, account: String) throws {
        directory = root.appending(path: Self.scope(account), directoryHint: .isDirectory)
        let manager = FileManager.default
        var candidates: [UUID: [CityRevision]] = [:]
        var queued = Set<UUID>()
        for folder in ["Synced", "Pending"] {
            let url = directory.appending(path: folder)
            try manager.createDirectory(at: url, withIntermediateDirectories: true)
            for file in try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            where file.pathExtension == "lincity" {
                guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else {
                    continue
                }
                do {
                    let transaction = try SaveTransaction.decode(Data(contentsOf: file), expectedID: id)
                    candidates[id] = transaction.cities.map(\.revision)
                    if folder == "Pending" { queued.insert(id) }
                } catch {
                    warnings.append("\(file.lastPathComponent) — \(error.localizedDescription)")
                }
            }
        }
        // Directory enumeration and network delivery have no guaranteed order.
        while !candidates.isEmpty {
            let previousCount = candidates.count
            for (id, entries) in candidates where ready(entries) {
                do { try index(entries, pending: queued.contains(id)) } catch {
                    warnings.append(error.localizedDescription)
                }
                candidates.removeValue(forKey: id)
            }
            if previousCount == candidates.count {
                warnings.append(SaveError.missingRevision.localizedDescription)
                break
            }
        }
    }

    static func scope(_ account: String) -> String {
        SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func url(for id: UUID, pending: Bool) -> URL {
        directory.appending(path: pending ? "Pending" : "Synced").appending(path: id.uuidString + ".lincity")
    }

    func open(_ id: UUID) throws -> CitySession {
        guard let file = files[id] else { throw SaveError.missingRevision }
        let data = try Data(contentsOf: url(for: file, pending: pending.contains(file)))
        let transaction = try SaveTransaction.decode(data, expectedID: file)
        guard let city = transaction.cities.first(where: { $0.revision == revisions[id] }) else {
            throw SaveError.invalidSave
        }
        return city.session
    }

    func ready(_ entries: [CityRevision]) -> Bool {
        entries.allSatisfy { entry in entry.parents.allSatisfy { revisions[$0] != nil } }
    }

    private mutating func index(_ entries: [CityRevision], pending isPending: Bool) throws {
        for entry in entries {
            guard revisions[entry.id] == nil,
                entry.parents.allSatisfy({ revisions[$0]?.cityID == entry.cityID }),
                !entry.parents.isEmpty || !revisions.values.contains(where: { $0.cityID == entry.cityID })
            else { throw SaveError.invalidSave }
        }
        let file = entries[0].id
        for entry in entries {
            revisions[entry.id] = entry
            files[entry.id] = file
            heads.subtract(entry.parents)
            heads.insert(entry.id)
        }
        if isPending { pending.append(file) }
    }

    mutating func commit(_ transaction: SaveTransaction, downloaded: Data? = nil) throws {
        var candidate = self
        try candidate.index(transaction.cities.map(\.revision), pending: downloaded == nil)
        let destination = url(for: transaction.id, pending: downloaded == nil)
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw SaveError.invalidSave }
        let data = try downloaded ?? transaction.encoded()
        try data.write(to: destination, options: .atomic)
        self = candidate
    }

    mutating func acknowledge(_ id: UUID) throws {
        try FileManager.default.moveItem(at: url(for: id, pending: true), to: url(for: id, pending: false))
        pending.removeAll { $0 == id }
    }
}
