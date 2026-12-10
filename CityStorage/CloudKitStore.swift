import CloudKit
import Foundation

extension CityLibrary {
    /// Remember this opaque identifier locally so the same library can reopen without a network.
    public static func currentAccount(containerID: String) async throws -> String {
        try await CloudKitStore(containerID: containerID).identity()
    }

    /// Use the last verified account offline. A different account always gets its own directory.
    public static func open(root: URL, containerID: String, account: String, device: String) async throws
        -> CityLibrary
    {
        let library = try CityLibrary(
            root: root, account: account, device: device,
            cloud: CloudKitStore(containerID: containerID))
        await library.startSync()
        return library
    }
}

/// Each private zone holds immutable assets. Inventory requests omit asset contents.
actor CloudKitStore: SaveCloud {
    // Older clients only read UUID record names. Keep deletion markers separate from saves.
    private static let cityDeletionPrefix = "deleted-"
    private static let revisionDeletionPrefix = "deleted-revision-"
    private let container: CKContainer
    private let containerID: String
    private var database: CKDatabase { container.privateCloudDatabase }

    init(containerID: String) {
        self.containerID = containerID
        container = CKContainer(identifier: containerID)
    }

    func identity() async throws -> String {
        guard try await container.accountStatus() == .available else { throw SaveError.accountChanged }
        let user = try await container.userRecordID()
        return SaveArchive.scope(containerID + "/" + user.recordName)
    }

    private func zone(for account: String) async throws -> CKRecordZone.ID {
        guard try await identity() == account else { throw SaveError.accountChanged }
        return CKRecordZone.ID(zoneName: "Cities-" + account, ownerName: CKCurrentUserDefaultName)
    }

    func inventory(account: String) async throws -> CloudInventory {
        let zoneID = try await zone(for: account)
        do {
            _ = try await database.recordZone(for: zoneID)
        } catch let error as CKError where error.code == .zoneNotFound {
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
        }
        var token: CKServerChangeToken?
        var inventory = CloudInventory()
        repeat {
            let page = try await database.recordZoneChanges(inZoneWith: zoneID, since: token, desiredKeys: [])
            for (id, result) in page.modificationResultsByID {
                _ = try result.get()
                let name = id.recordName
                if let uuid = UUID(uuidString: name) {
                    inventory.revisions.insert(uuid)
                } else if name.hasPrefix(Self.revisionDeletionPrefix),
                    let revision = UUID(uuidString: String(name.dropFirst(Self.revisionDeletionPrefix.count)))
                {
                    inventory.deletions.revisions.insert(revision)
                } else if name.hasPrefix(Self.cityDeletionPrefix),
                    let city = UUID(uuidString: String(name.dropFirst(Self.cityDeletionPrefix.count)))
                {
                    inventory.deletions.cities.insert(city)
                }
            }
            token = page.changeToken
            if !page.moreComing { break }
        } while true
        guard try await identity() == account else { throw SaveError.accountChanged }
        return inventory
    }

    func markDeleted(_ deletions: SaveDeletions, account: String) async throws {
        let zoneID = try await zone(for: account)
        let names = deletions.cities.map { Self.cityDeletionPrefix + $0.uuidString }
            + deletions.revisions.map { Self.revisionDeletionPrefix + $0.uuidString }
        for start in stride(from: 0, to: names.count, by: 200) {
            try Task.checkCancellation()
            let markers = names[start..<min(start + 200, names.count)].map { name in
                CKRecord(recordType: "CitySave", recordID: CKRecord.ID(recordName: name, zoneID: zoneID))
            }
            let result = try await database.modifyRecords(saving: markers, deleting: [], atomically: false)
            for item in result.saveResults.values {
                do { _ = try item.get() } catch let error as CKError where error.code == .serverRecordChanged {
                    // Another device already saved the same marker.
                }
            }
        }
        guard try await identity() == account else { throw SaveError.accountChanged }
    }

    func download(_ id: UUID, account: String) async throws -> Data {
        let zoneID = try await zone(for: account)
        let record = try await database.record(for: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
        guard record.recordType == "CitySave", let asset = record["snapshot"] as? CKAsset,
            let file = asset.fileURL
        else { throw SaveError.invalidSave }
        let data = try Data(contentsOf: file)
        guard try await identity() == account else { throw SaveError.accountChanged }
        return data
    }

    func upload(_ id: UUID, from file: URL, account: String) async throws {
        let zoneID = try await zone(for: account)
        let record = CKRecord(
            recordType: "CitySave", recordID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
        record["snapshot"] = CKAsset(fileURL: file)
        _ = try await database.save(record)
        guard try await identity() == account else { throw SaveError.accountChanged }
    }
}
