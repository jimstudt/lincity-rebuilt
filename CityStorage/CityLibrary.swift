import Foundation

struct CloudInventory: Sendable {
    var revisions: Set<UUID> = []
    var deletions = SaveDeletions()
}

protocol SaveCloud: Sendable {
    func inventory(account: String) async throws -> CloudInventory
    func download(_ id: UUID, account: String) async throws -> Data
    func upload(_ id: UUID, from file: URL, account: String) async throws
    func markDeleted(_ deletions: SaveDeletions, account: String) async throws
}

public enum SyncStatus: Equatable, Sendable {
    case localOnly, pending, synchronized
    case needsAttention(String)
}

public struct LibraryState: Sendable {
    /// More than one current revision for the same city is an unresolved choice.
    public let current: [UUID: [CityRevision]]
    public let deletedCities: Set<UUID>
    public let deletedRevisions: Set<UUID>
    public let pending: Set<UUID>
    public let isLocalOnly: Bool
    public let syncError: String?
    public let localWarnings: [String]

    public func status(of revision: CityRevision) -> SyncStatus {
        if isLocalOnly { return .localOnly }
        guard pending.contains(revision.id) else { return .synchronized }
        if let syncError { return .needsAttention(syncError) }
        return .pending
    }

    public func alternatives(to session: CitySession) -> [CityRevision] {
        guard let base = session.revision else { return [] }
        return current[base.cityID, default: []].filter { $0.id != base.id }
    }
}

public actor CityLibrary {
    private var archive: SaveArchive
    private let account: String
    private let device: String
    private let cloud: (any SaveCloud)?
    private var syncing = false
    private var syncError: String?
    private var observers: [UUID: AsyncStream<LibraryState>.Continuation] = [:]
    private var worker: Task<Void, Never>?
    private var wake: AsyncStream<Void>.Continuation?

    init(root: URL, account: String, device: String, cloud: (any SaveCloud)?) throws {
        guard !account.isEmpty, !device.isEmpty else { throw SaveError.invalidSave }
        archive = try SaveArchive(root: root, account: account)
        self.account = account
        self.device = device
        self.cloud = cloud
    }

    /// A first launch without an iCloud identity must never assign those saves to a later sign-in.
    public static func local(root: URL, device: String) throws -> CityLibrary {
        try CityLibrary(root: root, account: "local", device: device, cloud: nil)
    }

    deinit {
        worker?.cancel()
        wake?.finish()
        for observer in observers.values { observer.finish() }
    }

    public var state: LibraryState {
        let heads = archive.heads.compactMap { archive.revisions[$0] }.filter {
            !archive.deletions.cities.contains($0.cityID)
        }.sorted {
            $0.id.uuidString < $1.id.uuidString
        }
        let queued = Set(archive.pending)
        return LibraryState(
            current: Dictionary(grouping: heads, by: \.cityID),
            deletedCities: archive.deletions.cities,
            deletedRevisions: archive.deletions.revisions,
            pending: cloud == nil
                ? [] : Set(archive.files.compactMap { queued.contains($0.value) ? $0.key : nil }),
            isLocalOnly: cloud == nil, syncError: syncError, localWarnings: archive.warnings)
    }

    public func updates() -> AsyncStream<LibraryState> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(
            of: LibraryState.self, bufferingPolicy: .bufferingNewest(1))
        observers[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.removeObserver(id) } }
        continuation.yield(state)
        return stream
    }

    private func removeObserver(_ id: UUID) { observers[id] = nil }

    private func publish() {
        let value = state
        for observer in observers.values { observer.yield(value) }
    }

    public func history(of city: UUID) -> [CityRevision] {
        archive.revisions.values.filter { $0.cityID == city && !archive.isDeleted($0) }
            .sorted { $0.savedAt > $1.savedAt }
    }

    public func open(_ revision: UUID) throws -> CitySession {
        guard let city = archive.revisions[revision], !archive.isDeleted(city) else {
            throw SaveError.missingRevision
        }
        return try archive.open(revision)
    }

    public func delete(_ city: UUID) throws {
        if archive.deletions.cities.contains(city) { return }
        guard archive.revisions.values.contains(where: { $0.cityID == city }) else {
            throw SaveError.missingRevision
        }
        try delete(SaveDeletions(cities: [city]))
    }

    public func deleteEarlierVersions(of city: UUID, revisions: Set<UUID>) throws {
        guard revisions.allSatisfy({ archive.revisions[$0]?.cityID == city && !archive.heads.contains($0) }) else {
            throw SaveError.staleConflict
        }
        try delete(SaveDeletions(revisions: revisions))
    }

    private func delete(_ deletions: SaveDeletions) throws {
        try archive.markDeleted(deletions)
        publish()
        wake?.yield()
    }

    /// Saving an older open session makes a sibling of any incoming edits.
    public func save(_ session: CitySession) throws -> CitySession {
        var saved = session
        if let base = saved.revision {
            if archive.deletions.cities.contains(base.cityID) {
                // A city can still be running when its named save is deleted.
                saved.revision = nil
            } else if archive.revisions[base.id] != base {
                throw SaveError.missingRevision
            }
        }
        let city = try SavedCity(saved, device: device, parents: saved.revision.map { [$0.id] } ?? [])
        try commit([city])
        saved.name = city.revision.name
        saved.revision = city.revision
        return saved
    }

    /// Resolve exactly the two versions the player reviewed. Other branches stay visible.
    public func resolve(continuing chosen: UUID, other: UUID, keepingOtherAs name: String? = nil) throws
        -> [CityRevision]
    {
        guard chosen != other, archive.heads.contains(chosen), archive.heads.contains(other),
            archive.revisions[chosen]?.cityID == archive.revisions[other]?.cityID
        else { throw SaveError.staleConflict }
        var cities = [try SavedCity(open(chosen), device: device, parents: [chosen, other])]
        if let name {
            var copy = try open(other)
            copy.revision = nil
            copy.name = name
            cities.append(try SavedCity(copy, device: device, parents: []))
        }
        try commit(cities)
        return cities.map(\.revision)
    }

    private func commit(_ cities: [SavedCity]) throws {
        try archive.commit(SaveTransaction(cities))
        publish()
        wake?.yield()
    }

    /// Start once per open library. Local edits wake the worker immediately, even during a transfer.
    public func startSync(interval: Duration = .seconds(60)) {
        guard cloud != nil, worker == nil, interval > .zero else { return }
        let (signals, continuation) = AsyncStream.makeStream(
            of: Void.self, bufferingPolicy: .bufferingNewest(1))
        wake = continuation
        worker = Task { [weak self] in
            let timer = Task {
                while !Task.isCancelled {
                    try await Task.sleep(for: interval)
                    continuation.yield()
                }
            }
            defer { timer.cancel() }
            for await _ in signals { await self?.synchronize() }
        }
        continuation.yield()
    }

    public func stopSync() {
        wake?.finish()
        wake = nil
        worker?.cancel()
        worker = nil
    }

    public func synchronize() async {
        guard let cloud, !syncing else { return }
        syncing = true
        defer {
            syncing = false
            publish()
        }
        do {
            let remote = try await cloud.inventory(account: account)
            try archive.markDeleted(remote.deletions)
            let unsynced = SaveDeletions(
                cities: archive.deletions.cities.subtracting(remote.deletions.cities),
                revisions: archive.deletions.revisions.subtracting(remote.deletions.revisions))
            if unsynced != SaveDeletions() {
                try await cloud.markDeleted(unsynced, account: account)
            }
            for id in archive.pending {
                try Task.checkCancellation()
                let file = archive.url(for: id, pending: true)
                let data = try Data(contentsOf: file)
                _ = try SaveTransaction.decode(data, expectedID: id)
                if remote.revisions.contains(id) {
                    // The server may have accepted this write just before the previous process exited.
                    guard try await cloud.download(id, account: account) == data else {
                        throw SaveError.invalidSave
                    }
                } else {
                    try await cloud.upload(id, from: file, account: account)
                }
                try archive.acknowledge(id)
            }
            try await receive(remote.revisions.subtracting(archive.files.values), from: cloud)
            syncError = nil
        } catch {
            syncError = error.localizedDescription
        }
    }

    private func receive(_ ids: Set<UUID>, from cloud: any SaveCloud) async throws {
        var remaining = ids
        var failure: (any Error)?
        var waiting: [UUID: Set<UUID>] = [:]
        while !remaining.isEmpty {
            let before = remaining.count
            for id in remaining {
                if let parents = waiting[id], !parents.allSatisfy({ archive.revisions[$0] != nil }) {
                    continue
                }
                try Task.checkCancellation()
                do {
                    let data = try await cloud.download(id, account: account)
                    let transaction = try SaveTransaction.decode(data, expectedID: id)
                    let entries = transaction.cities.map(\.revision)
                    guard archive.ready(entries) else {
                        waiting[id] = Set(entries.flatMap(\.parents))
                        continue
                    }
                    try archive.commit(transaction, downloaded: data)
                } catch {
                    failure = error
                }
                remaining.remove(id)
            }
            if remaining.count == before { throw failure ?? SaveError.missingRevision }
        }
        if let failure { throw failure }
    }
}
