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

    func inventory(account: String) async throws -> Set<UUID> {
        let zoneID = try await zone(for: account)
        do {
            _ = try await database.recordZone(for: zoneID)
        } catch let error as CKError where error.code == .zoneNotFound {
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
        }
        var token: CKServerChangeToken?
        var ids = Set<UUID>()
        repeat {
            let page = try await database.recordZoneChanges(inZoneWith: zoneID, since: token, desiredKeys: [])
            for (id, result) in page.modificationResultsByID {
                _ = try result.get()
                if let uuid = UUID(uuidString: id.recordName) { ids.insert(uuid) }
            }
            token = page.changeToken
            if !page.moreComing { break }
        } while true
        guard try await identity() == account else { throw SaveError.accountChanged }
        return ids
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
