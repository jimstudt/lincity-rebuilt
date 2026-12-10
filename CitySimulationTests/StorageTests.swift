import Foundation
import Testing

@testable import CitySimulation
@testable import CityStorage

private actor TestCloud: SaveCloud {
    var account = "owner"
    var records: [UUID: Data] = [:]
    var deletions = SaveDeletions()
    var unavailable = false
    var interruptAfterUpload = false
    var writes = 0

    func changeAccount(to name: String) { account = name }
    func setOffline(_ value: Bool) { unavailable = value }
    func interrupt() { interruptAfterUpload = true }
    func deliver(_ data: Data, id: UUID) { records[id] = data }

    private func check(_ expected: String) throws {
        guard account == expected else { throw SaveError.accountChanged }
        if unavailable { throw URLError(.notConnectedToInternet) }
    }

    func inventory(account: String) throws -> CloudInventory {
        try check(account)
        return CloudInventory(revisions: Set(records.keys), deletions: deletions)
    }

    func markDeleted(_ markers: SaveDeletions, account: String) throws {
        try check(account)
        deletions.cities.formUnion(markers.cities)
        deletions.revisions.formUnion(markers.revisions)
    }

    func download(_ id: UUID, account: String) throws -> Data {
        try check(account)
        return try #require(records[id])
    }

    func upload(_ id: UUID, from file: URL, account: String) throws {
        try check(account)
        #expect(records[id] == nil)
        records[id] = try Data(contentsOf: file)
        writes += 1
        if interruptAfterUpload {
            interruptAfterUpload = false
            throw URLError(.networkConnectionLost)
        }
    }
}

private final class Devices: Sendable {
    let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let cloud = TestCloud()
    let initial = CitySession(name: "Riverbend", city: .clearing(technology: 800_000, balance: 10_000_000))

    deinit { try? FileManager.default.removeItem(at: root) }

    func library(_ device: String, account: String = "owner") throws -> CityLibrary {
        try CityLibrary(root: root.appending(path: device), account: account, device: device, cloud: cloud)
    }

    func transfer(_ session: CitySession) async throws -> CitySession {
        let mac = try library("Mac")
        let pad = try library("iPad")
        let saved = try await mac.save(session)
        await mac.synchronize()
        await pad.synchronize()
        return try await pad.open(#require(saved.revision).id)
    }
}

struct StorageTests {
    private let site = Position(20, 20)

    @Test("An offline deletion survives restart and hides earlier versions and concurrent saves on other devices")
    func deleteCity() async throws {
        let devices = Devices()
        var playing = try await devices.transfer(devices.initial)
        let first = try #require(playing.revision)
        let mac = try devices.library("Mac")
        let pad = try devices.library("iPad")
        playing.city.step()
        let updated = try await mac.save(playing)
        let second = try #require(updated.revision)
        await devices.cloud.setOffline(true)
        try await pad.delete(first.cityID)
        let restarted = try devices.library("iPad")
        #expect(await restarted.state.current.isEmpty)
        #expect(await restarted.history(of: first.cityID).isEmpty)
        await #expect(throws: SaveError.missingRevision) { try await restarted.open(first.id) }
        await devices.cloud.setOffline(false)
        await mac.synchronize()
        await restarted.synchronize()
        await mac.synchronize()
        #expect(await restarted.state.current.isEmpty)
        #expect(await mac.state.current.isEmpty)
        await #expect(throws: SaveError.missingRevision) { try await mac.open(second.id) }
        let replacement = try await mac.save(updated)
        #expect(replacement.revision?.cityID != first.cityID)
        #expect(replacement.revision?.parents.isEmpty == true)
        #expect(replacement.city == playing.city)
    }

    @Test("Deleting earlier versions syncs across devices while preserving all current branches")
    func deleteEarlierVersions() async throws {
        let devices = Devices()
        let original = try await devices.transfer(devices.initial)
        let first = try #require(original.revision)
        let mac = try devices.library("Mac")
        let pad = try devices.library("iPad")
        let macVersion = try #require(try await mac.save(original).revision)
        let padVersion = try #require(try await pad.save(original).revision)
        await pad.synchronize()
        await mac.synchronize()

        await #expect(throws: SaveError.staleConflict) {
            try await mac.deleteEarlierVersions(of: first.cityID, revisions: [first.id, macVersion.id])
        }
        #expect(try await mac.open(first.id).city == original.city)
        await devices.cloud.setOffline(true)
        try await mac.deleteEarlierVersions(of: first.cityID, revisions: [first.id])
        let restarted = try devices.library("Mac")
        await #expect(throws: SaveError.missingRevision) { try await restarted.open(first.id) }
        #expect(Set(await restarted.history(of: first.cityID).map(\.id)) == [macVersion.id, padVersion.id])

        await devices.cloud.setOffline(false)
        await restarted.synchronize()
        await pad.synchronize()
        await #expect(throws: SaveError.missingRevision) { try await pad.open(first.id) }
        #expect(try await pad.open(macVersion.id).city == original.city)
        #expect(try await pad.open(padVersion.id).city == original.city)
        #expect(Set(await pad.state.current[first.cityID, default: []].map(\.id)) == [macVersion.id, padVersion.id])
    }

    @Test("A28, A38, A40 · Offline rename and progress survive restart and a lost upload acknowledgement")
    func roundTrip() async throws {
        let devices = Devices()
        var original = devices.initial
        try original.city.build(.monument, at: site)
        original.city.world.buildings[site]?.inventory.jobs = 150_000
        original.city.surveyCoal()
        original.focus = site
        var remote = try await devices.transfer(original)
        let base = try #require(remote.revision)
        #expect(remote.city == original.city && remote.focus == site)
        let mac = try devices.library("Mac")
        var active = try await mac.open(base.id)
        try active.city.build(.track, at: Position(5, 5))
        await devices.cloud.setOffline(true)
        remote.city.step()
        remote.name = "New Riverbend"
        let pad = try devices.library("iPad")
        let saved = try await pad.save(remote)
        let revision = try #require(saved.revision)
        #expect(revision.cityID == base.cityID && revision.parents == [base.id])
        await pad.synchronize()
        #expect(await pad.state.syncError != nil)
        let restarted = try devices.library("iPad")
        #expect(await restarted.state.status(of: revision) == .pending)
        #expect(try await restarted.open(revision.id).city == remote.city)
        await devices.cloud.setOffline(false)
        await devices.cloud.interrupt()
        await restarted.synchronize()
        #expect(await restarted.state.pending == [revision.id])
        await restarted.synchronize()
        #expect(await restarted.state.status(of: revision) == .synchronized)
        #expect(await devices.cloud.writes == 2)
        await mac.synchronize()
        await mac.synchronize()
        #expect(await mac.state.alternatives(to: active) == [revision])
        #expect(active.city.day == 0 && active.city.world.buildings[Position(5, 5)] != nil)
        let received = try await mac.open(revision.id)
        #expect(received.city == remote.city && received.city.day == 1 && received.city.world.isSurveyed)
        #expect(received.city.world.buildings[site]?.inventory.jobs == 150_000)
        let local = try await mac.save(active)
        #expect(local.revision?.parents == [base.id])
        #expect(await mac.state.current[base.cityID]?.count == 2)
    }

    @Test("A39, A84, A85 · Conflicts survive deferral and resolve on both devices", arguments: [false, true])
    func conflict(keepBoth: Bool) async throws {
        let devices = Devices()
        var farm = try await devices.transfer(devices.initial)
        var market = farm
        let mac = try devices.library("Mac")
        let pad = try devices.library("iPad")
        try farm.city.build(.farm, at: site)
        try market.city.build(.market, at: site)
        let first = try await mac.save(farm)
        let second = try await pad.save(market)
        let a = try #require(first.revision)
        let b = try #require(second.revision)
        #expect(a.device == "Mac" && b.device == "iPad" && a.savedAt <= b.savedAt)
        await pad.synchronize()
        await mac.synchronize()
        let restarted = try devices.library("Mac")
        let choices = await restarted.state.current[a.cityID, default: []]
        #expect(Set(choices.map(\.id)) == [a.id, b.id])
        let result = try await restarted.resolve(
            continuing: a.id, other: b.id,
            keepingOtherAs: keepBoth ? "Market town" : nil)
        #expect(result[0].parents == [a.id, b.id])
        await restarted.synchronize()
        await pad.synchronize()
        await pad.synchronize()
        let reopened = try devices.library("iPad")
        #expect(await reopened.state.current[a.cityID] == [result[0]])
        #expect(try await reopened.open(result[0].id).city == farm.city)
        #expect(try await reopened.open(b.id).city == market.city)
        #expect(await reopened.history(of: a.cityID).count == 4)
        if keepBoth {
            try #require(result.count == 2)
            #expect(result[1].cityID != a.cityID)
            var playing = try await restarted.open(result[0].id)
            playing.city.step()
            _ = try await restarted.save(playing)
            await restarted.synchronize()
            await reopened.synchronize()
            #expect(await reopened.state.current.count == 2)
            #expect(await reopened.state.current[a.cityID]?.first?.day == 1)
            #expect(try await reopened.open(result[1].id).city == market.city)
        } else {
            #expect(await reopened.state.current.count == 1)
        }
    }

    @Test("A30, A37, A83 · A real filesystem failure leaves the last save and upload queue intact")
    func writeFailure() async throws {
        let devices = Devices()
        let mac = try devices.library("Mac")
        var active = try await mac.save(devices.initial)
        let previous = try #require(active.revision)
        await mac.synchronize()
        let folder = devices.root.appending(path: "Mac").appending(path: SaveArchive.scope("owner"))
        let pending = folder.appending(path: "Pending")
        let legacy = folder.appending(path: "Synced/opening.scn")
        let bytes = Data([31, 139, 8, 0])
        try bytes.write(to: legacy)
        let manager = FileManager.default
        try manager.removeItem(at: pending)
        try bytes.write(to: pending)
        active.city.step()
        await #expect(throws: (any Error).self) { try await mac.save(active) }
        #expect(await mac.state.pending.isEmpty)
        #expect(try await mac.open(previous.id).city.day == 0)
        await mac.synchronize()
        #expect(await devices.cloud.writes == 1)
        try manager.removeItem(at: pending)
        try manager.createDirectory(at: pending, withIntermediateDirectories: false)
        let retry = try await mac.save(active)
        let restarted = try devices.library("Mac")
        #expect(await restarted.state.pending == [try #require(retry.revision).id])
        await restarted.synchronize()
        #expect(await devices.cloud.writes == 2)
        #expect(try Data(contentsOf: legacy) == bytes)
    }

    @Test("A42 · A new account sees neither the first account’s saves nor its pending uploads")
    func accountChange() async throws {
        let devices = Devices()
        let mac = try devices.library("Mac")
        let local = try await mac.save(devices.initial)
        await devices.cloud.changeAccount(to: "other")
        await mac.synchronize()
        let other = try devices.library("Mac", account: "other")
        await other.synchronize()
        #expect(await other.state.current.isEmpty)
        #expect(await devices.cloud.records.isEmpty)
        #expect(await mac.state.syncError == SaveError.accountChanged.localizedDescription)
        #expect(try await mac.open(#require(local.revision).id).city == local.city)
        await devices.cloud.changeAccount(to: "owner")
        await mac.synchronize()
        #expect(await devices.cloud.writes == 1)
    }

    @Test("A41 · Bad and future downloads remain remote and leave the previous revision playable")
    func invalidDownload() async throws {
        let devices = Devices()
        let saved = try await devices.transfer(devices.initial)
        let pad = try devices.library("iPad")
        let id = UUID()
        let future = try PropertyListSerialization.data(
            fromPropertyList: ["format": "org.lincity.save", "version": 2],
            format: .binary, options: 0)
        for (data, error) in [(Data(future.prefix(20)), SaveError.invalidSave), (future, .newerFormat)] {
            await devices.cloud.deliver(data, id: id)
            await pad.synchronize()
            #expect(await pad.state.syncError == error.localizedDescription)
            #expect(await devices.cloud.records[id] == data)
            #expect(try await pad.open(#require(saved.revision).id).city == saved.city)
        }
    }
}

extension StorageTests {
    @Test(
        "A28, A38 · Automatic sync wakes on save and retries offline transfers without a manual refresh",
        .timeLimit(.minutes(1)))
    func automatic() async throws {
        let devices = Devices()
        let mac = try devices.library("Mac")
        let pad = try devices.library("iPad")
        await devices.cloud.setOffline(true)
        let changes = await pad.updates()
        await mac.startSync(interval: .milliseconds(50))
        await pad.startSync(interval: .milliseconds(50))
        let saved = try await mac.save(devices.initial)
        let revision = try #require(saved.revision)
        var sawOffline = false
        for await update in changes {
            if update.syncError != nil {
                sawOffline = true
                await devices.cloud.setOffline(false)
            }
            if update.current[revision.cityID] == [revision] { break }
        }
        await mac.stopSync()
        await pad.stopSync()
        #expect(sawOffline)
        #expect(try await pad.open(revision.id).city == saved.city)
    }

    @Test("A44, A48, A70 · A paused city remembers demolition, household dates and the next overlay charge")
    func paused() async throws {
        let devices = Devices()
        var city = devices.initial.city
        let station = Position(70, 70)
        let recent = Position(30, 30)
        let gone = Position(40, 40)
        try city.build(.substation, at: station)
        city.clock.selectSpeed(.slow)
        city.setPowerOverlay(mainMap: true, overview: false)
        city.setPowerOverlay(mainMap: false, overview: false)
        for _ in 0..<10 { city.step() }
        for point in [site, recent, gone] { try city.build(.residenceLL, at: point) }
        city.world.buildings[recent]?.lastStarvationDay = 0
        city.world.buildings[gone]?.population = 37
        city.clock.pause()
        try city.bulldoze(at: gone)
        city.setPowerOverlay(mainMap: true, overview: false)
        var restored = try await devices.transfer(CitySession(name: "Paused", city: city)).city
        restored.step()
        #expect(restored == city && restored.day == 10 && restored.clock.speed == .slow)
        #expect(restored.world.buildings[gone] == nil && restored.populationPool == 137)
        #expect(
            restored.starvationBand(at: site) == .healthy && restored.starvationBand(at: recent) == .recent)
        #expect(restored.power.grids[0].overlayDemand == 0)
        restored.clock.resume()
        restored.step()
        #expect(restored.power.grids[0].overlayDemand == 1)
        restored.setPowerOverlay(mainMap: false, overview: false)
        restored.step()
        #expect(restored.power.grids[0].overlayDemand == 0)
    }

    @Test("A51, A56 · Former landfill, market exclusions and directional port settings travel with the save")
    func mapAndTrade() async throws {
        let devices = Devices()
        var city = devices.initial.city
        let area = site.square(side: 4)
        for (i, point) in area.enumerated() {
            city.world[point].wasLandfill = true
            city.world[point].ore = 200 + i
        }
        try city.build(.track, at: site)
        try city.bulldoze(at: site)
        let market = Position(40, 40)
        let port = Position(60, 60)
        let link = market.offset(-1, 0)
        let west = port.offset(-1, 0)
        for y in 60...63 { city.world[Position(64, y)].terrain = .river }
        try city.build(.market, at: market)
        try city.build(.port, at: port)
        for point in [link, west] { try city.build(.track, at: point) }
        city.world.buildings[market]?.inventory.coal = 1_000
        city.world.buildings[west]?.inventory.steel = 10
        city.setTrade(.exchange, for: .coal, enabled: false, at: market)
        city.setTrade(.importing, for: .coal, enabled: true, at: port)
        city.setTrade(.exporting, for: .steel, enabled: true, at: port)
        var restored = try await devices.transfer(CitySession(name: "Port", city: city)).city
        #expect(restored == city)
        for (i, point) in area.enumerated() {
            #expect(restored.world[point].wasLandfill && restored.world[point].ore == 200 + i)
        }
        for kind in [BuildingKind.oreMine, .landfill] {
            #expect(throws: ConstructionError.formerLandfill(site)) { try restored.build(kind, at: site) }
        }
        restored.exchange(at: market, with: link)
        #expect(restored.world.buildings[link]?.inventory.coal == 0)
        restored.step()
        #expect(restored.world.buildings[west]?.inventory.coal == 32)
        #expect(restored.world.buildings[west]?.inventory.steel == 5)
    }
}

extension StorageTests {
    @Test("A42 · First launch without an account keeps local cities separate after sign-in")
    func firstLaunch() async throws {
        let devices = Devices()
        let root = devices.root.appending(path: "Mac")
        let local = try CityLibrary.local(root: root, device: "Mac")
        let session = try await local.save(devices.initial)
        let revision = try #require(session.revision)
        let reopened = try CityLibrary.local(root: root, device: "Mac")
        #expect(await reopened.state.status(of: revision) == .localOnly)
        #expect(try await reopened.open(revision.id).city == session.city)
        let signedIn = try devices.library("Mac")
        await signedIn.synchronize()
        #expect(await signedIn.state.current.isEmpty)
        #expect(await devices.cloud.writes == 0)
    }

    @Test("A30 · A truncated local revision is reported and its valid predecessor remains available")
    func localCorruption() async throws {
        let devices = Devices()
        let mac = try devices.library("Mac")
        var session = try await mac.save(devices.initial)
        let first = try #require(session.revision)
        session.city.step()
        let saved = try await mac.save(session)
        let second = try #require(saved.revision)
        let file = devices.root.appending(path: "Mac").appending(path: SaveArchive.scope("owner"))
            .appending(path: "Pending").appending(path: second.id.uuidString + ".lincity")
        try Data([0]).write(to: file)
        await #expect(throws: SaveError.invalidSave) { try await mac.open(second.id) }
        let restarted = try devices.library("Mac")
        #expect(await restarted.state.localWarnings.count == 1)
        #expect(await restarted.state.current[first.cityID] == [first])
        #expect(try await restarted.open(first.id).city == devices.initial.city)
        await restarted.synchronize()
        #expect(await devices.cloud.writes == 1)
    }
}
