import CitySimulation
import CityStorage
import Security
import SwiftUI

enum Tool: Equatable, Codable {
    case inspect, demolish
    case build(BuildingKind)
}
enum Dialog: String, Identifiable {
    case new, library, save, help, trade, remove, survey, launch, quoteChanged, reports, buildingAtlas, classicTiles
    var id: Self { self }
    var usesFullScreenOnPad: Bool { self == .reports || self == .buildingAtlas || self == .help }
}

struct Notice: Identifiable, Codable {
    var id = UUID()
    let day: Int
    let text: String
    var point: Position?
    var detail: String?
}

@Observable final class Game {
    // Camera, pointer and sidebar changes leave the uploaded city cells reusable.
    @ObservationIgnored private(set) var mapRevision: UInt64 = 0
    @ObservationIgnored private var sessionRevision: UInt64 = 0
    @ObservationIgnored private var advancing = false
    #if os(macOS)
        private(set) var reportRevision: UInt64 = 0
    #endif
    var session: CitySession {
        didSet {
            sessionRevision &+= 1
            mapRevision &+= 1
            #if os(macOS)
                if session.city.day / Simulation.daysPerMonth != oldValue.city.day / Simulation.daysPerMonth
                    || session.name != oldValue.name {
                    reportRevision &+= 1
                }
            #endif
            updateUnhousedWarning(wasVisible: showsUnhousedWarning)
        }
    }
    var city: Simulation {
        get { session.city }
        _modify { yield &session.city }
    }
    private(set) var showsUnhousedWarning = false
    private(set) var showsGuidedTour = false
    @ObservationIgnored private var guidedTourPreferences: UserDefaults?
    @ObservationIgnored private var guidedTourPending = false
    private static let guidedTourPreference = "HasSeenCityGuidedTour"
    private(set) var tileSetChoice: TileSetChoice = .defaultTiles
    @ObservationIgnored private var tileSetPreferences: UserDefaults?
    private static let tileSetPreference = "TileSetChoice"
    private(set) var isDownloadingClassicTiles = false
    @ObservationIgnored private var classicDownloadTask: Task<Void, Never>?
    private static var classicTileDirectory: URL {
        storageRoot.appending(path: "Tile Sets/Classic", directoryHint: .isDirectory)
    }
    var camera: Camera
    var inspection: TileInspection?
    private(set) var actionSite: Position?
    var hover: Position?
    private(set) var demolitionPreview: DemolitionSelection?
    var drag: BuildingDrag?
    @ObservationIgnored var dragCancelled = false
    var tool = Tool.inspect
    var overwrite = false
    var layer = Layer.normal { didSet { mapRevision &+= 1; legendHidden = false } }
    var legendHidden = false
    #if os(macOS)
        var dashboards: [Dashboard] = [.resources, .people]
        var overviewExpanded = true
    #else
        var dashboards: [Dashboard] = []
        var panelOrigins: [Dashboard: CGPoint] = [:]
    #endif

    func setDashboard(_ panel: Dashboard, open: Bool) {
        dashboards.removeAll { $0 == panel }
        if open { dashboards.append(panel) }
    }
    var transitResource = Commodity.ore { didSet { mapRevision &+= 1 } }
    var left = true
    var right = true
    var log: [Notice] = []
    var dialog: Dialog?
    var message: String?
    var working = false
    var library: CityLibrary?
    var status: LibraryState?
    var history: [CityRevision] = []
    var active = true {
        didSet {
            previous = nil
            if !active {
                inspection = nil
                clearDemolitionPreview()
            }
        }
    }
    @ObservationIgnored private var previous: ContinuousClock.Instant?
    #if os(macOS)
        var helpRequest = (id: UUID(), page: HelpPage.topic(.welcome))

        func openHelp(_ page: HelpPage, using openWindow: OpenWindowAction) {
            helpRequest = (UUID(), page)
            openWindow(id: "help")
        }
    #endif

    @ObservationIgnored var eventCount = 0
    private(set) var announcements: [Notice] = []

    func announce(_ entries: [Notice]) {
        guard !entries.isEmpty else { return }
        if announcements.isEmpty {
            city.clock.suspend(for: .blockingDialog)
            previous = nil
            inspection = nil
            cancelBuildingDrag()
            clearDemolitionPreview()
        }
        announcements.append(contentsOf: entries)
    }

    func acknowledgeAnnouncements() {
        guard !announcements.isEmpty else { return }
        announcements.removeAll()
        city.clock.endSuspension(for: .blockingDialog)
        previous = nil
        showGuidedTourIfReady()
    }
    @ObservationIgnored var resumeURL: URL?
    @ObservationIgnored var savedCity: Simulation?
    var logExpanded = false
    var inspectAfterRoute = false
    #if os(iOS)
        var selectedGroup: String?
    #endif

    var lastSavedDay: Int { session.revision?.day ?? 0 }
    var unsavedDays: Int { max(0, city.day - lastSavedDay) }

    // Keep protecting construction and other changes made while paused.
    var hasProgress: Bool {
        if unsavedDays > 0 { return true }
        guard let savedCity, let snapshot = try? SimulationSnapshot(city) else { return true }
        return snapshot.simulation != savedCity
    }

    private var removal: DemolitionSelection?

    init(seed: UInt64 = .random(in: .min ... .max), resumeURL: URL? = nil) {
        self.resumeURL = resumeURL
        var start = Simulation(seed: seed, start: .village)
        start.clock.pause()
        session = CitySession(name: "New Village", city: start)
        camera = Camera(focus: start.world.startingFocus)
        savedCity = start
        updateUnhousedWarning(wasVisible: false)
        note("Village ready. Select Resume to play.")
        restoreSession()
    }

    func restoreTileSetPreference(from preferences: UserDefaults = .standard) {
        tileSetPreferences = preferences
        if let name = preferences.string(forKey: Self.tileSetPreference),
            let choice = TileSetChoice(rawValue: name) {
            chooseTileSet(choice, offerDownload: false)
        }
    }

    func prepareGuidedTour(from preferences: UserDefaults = .standard) {
        guidedTourPreferences = preferences
        guidedTourPending = !preferences.bool(forKey: Self.guidedTourPreference)
        showGuidedTourIfReady()
    }

    private func showGuidedTourIfReady() {
        guard guidedTourPending, !showsGuidedTour, dialog == nil, announcements.isEmpty else { return }
        guidedTourPending = false
        city.clock.suspend(for: .blockingDialog)
        previous = nil
        showsGuidedTour = true
    }

    func finishGuidedTour() {
        guard showsGuidedTour else { return }
        guidedTourPreferences?.set(true, forKey: Self.guidedTourPreference)
        showsGuidedTour = false
        city.clock.endSuspension(for: .blockingDialog)
        previous = nil
    }

    #if DEBUG
    func resetGuidedTourPreference() {
        guidedTourPreferences?.removeObject(forKey: Self.guidedTourPreference)
    }
    #endif

    func chooseTileSet(_ choice: TileSetChoice) {
        chooseTileSet(choice, offerDownload: true)
    }

    private func chooseTileSet(_ choice: TileSetChoice, offerDownload: Bool) {
        guard choice != tileSetChoice else { return }
        do {
            if choice == .classic {
                let directory = Self.classicTileDirectory
                guard FileManager.default.fileExists(atPath: directory.path) else {
                    if offerDownload {
                        present(.classicTiles)
                        return
                    }
                    throw ClassicTileArchive.Failure.notInstalled
                }
                if MapRenderer.classic == nil {
                    let tiles = try PNGTileSet(directory: directory)
                    let renderer = try MapRenderer(tiles: tiles)
                    Tiles.classic = tiles
                    MapRenderer.classic = renderer
                }
            } else {
                _ = try MapRenderer.forTileSet(choice).get()
            }
            selectTileSet(choice)
        } catch {
            selectTileSet(.defaultTiles)
            note("Using Default tiles. \(error.localizedDescription)")
            if choice == .classic, offerDownload {
                present(.classicTiles)
                if dialog == .classicTiles {
                    message = "The installed Classic tiles couldn’t be opened. You can download a fresh copy."
                }
            }
        }
    }

    private func selectTileSet(_ choice: TileSetChoice) {
        tileSetChoice = choice
        tileSetPreferences?.set(choice.rawValue, forKey: Self.tileSetPreference)
    }

    func downloadClassicTiles() {
        guard dialog == .classicTiles, classicDownloadTask == nil else { return }
        message = nil
        isDownloadingClassicTiles = true
        let directory = Self.classicTileDirectory
        classicDownloadTask = Task { [weak self] in
            do {
                let staging = try await ClassicTileArchive.download(into: directory.deletingLastPathComponent())
                defer { try? FileManager.default.removeItem(at: staging) }
                try Task.checkCancellation()
                guard let self else { return }

                let tiles = try PNGTileSet(directory: staging)
                let renderer = try MapRenderer(tiles: tiles)
                let files = FileManager.default
                if files.fileExists(atPath: directory.path) {
                    _ = try files.replaceItemAt(directory, withItemAt: staging)
                } else {
                    try files.moveItem(at: staging, to: directory)
                }
                Tiles.classic = tiles
                MapRenderer.classic = renderer
                selectTileSet(.classic)
                dismiss()
            } catch {
                guard !Task.isCancelled, let self else { return }
                selectTileSet(.defaultTiles)
                message = "Couldn’t install Classic tiles. \(error.localizedDescription) Using Default tiles."
                classicDownloadTask = nil
                isDownloadingClassicTiles = false
            }
        }
    }

    func updateUnhousedWarning(wasVisible: Bool) {
        let count = session.city.populationPool
        let visible = count > 20 || (wasVisible && count > 0)
        if visible != showsUnhousedWarning { showsUnhousedWarning = visible }
    }

    func note(_ text: String, at point: Position? = nil) {
        log.append(Notice(day: city.day, text: text, point: point))
        if log.count > 250 { log.removeFirst() }
    }

    #if DEBUG
    func addTestingCredits() {
        city.addTestingCredits()
        note("Added 1,000,000 testing credits.")
        autosave()
    }

    func unlockNextTestingTechnology() {
        let tools = city.availableTools
        let peak = city.technology.peak
        guard let level = city.unlockNextTestingTechnology() else { return }
        note("Testing technology advanced to \(level.formatted()).")
        reportTechnologyChanges(previousTools: tools, previousPeak: peak)
        autosave()
    }
    #endif

    @concurrent
    static func advance(_ snapshot: Simulation, by elapsed: Duration) async -> Simulation {
        dispatchPrecondition(condition: .notOnQueue(.main))
        var next = snapshot
        next.advance(by: elapsed)
        return next
    }

    func tick(
        _ now: ContinuousClock.Instant,
        advance: @Sendable (Simulation, Duration) async -> Simulation = Game.advance
    ) async {
        guard !advancing else { return }
        let last = previous
        previous = now
        guard active, !city.clock.isPaused, let last, now > last else { return }

        let revision = sessionRevision
        let tools = city.availableTools
        let technologyPeak = city.technology.peak
        let elapsed = min(last.duration(to: now), .milliseconds(150))
        advancing = true
        defer { advancing = false }
        let next = await advance(city, elapsed)

        // Commands apply immediately to the displayed day. Never overwrite an edit,
        // a loaded city or a pause with a result computed from an older snapshot.
        guard !Task.isCancelled, active, previous == now, sessionRevision == revision else { return }
        city = next
        reportTechnologyChanges(previousTools: tools, previousPeak: technologyPeak)
        collectEvents()
    }

    private func reportTechnologyChanges(previousTools: Set<BuildingKind>, previousPeak: Int) {
        func milestone(_ text: String, detail: String? = nil) {
            let notice = Notice(day: city.day, text: text, detail: detail)
            log.append(notice)
            if log.count > 250 { log.removeFirst() }
            announce([notice])
        }
        for kind in BuildingKind.allCases where city.availableTools.contains(kind) && !previousTools.contains(kind) {
            // A drop in technology can temporarily take tools away. Announce the first discovery only.
            if previousPeak < kind.rules.unlock * 1_000 {
                milestone("Unlocked \(kind.title)", detail: kind.hint)
            } else {
                note("Unlocked \(kind.title)")
            }
        }
        let newPeak = city.technology.peak
        let monumentLimit = BuildingKind.monumentResearchTechnologyLimit
        if previousPeak < monumentLimit && newPeak >= monumentLimit {
            milestone("Monuments stop producing research at \(monumentLimit.formatted()) technology.")
        }
        let modernWindmills = BuildingKind.modernWindmillTechnology
        if previousPeak < modernWindmills && newPeak >= modernWindmills {
            milestone("Unlocked modern windmills. Windmills built at \(modernWindmills.formatted()) technology or higher can feed the grid.")
        }
    }

    func collectEvents(announceNew: Bool = true) {
        var entries: [Notice] = []
        for event in city.events.dropFirst(eventCount) {
            let entry: Notice
            switch event {
            case .fireStarted(let day, let p):
                entry = Notice(day: day, text: "Fire at \(p.x), \(p.y)", point: p)
            case .sustainabilityAchieved(let day):
                entry = Notice(day: day, text: "All six sustainability goals met!")
            case .launchReady(let day, let p):
                entry = Notice(day: day, text: "Rocket ready to launch", point: p)
            case .launchResult(let day, let p, let outcome):
                let text =
                    switch outcome {
                    case .failed: "Launch failed"
                    case .unmanned: "Uncrewed flight succeeded"
                    case .evacuation(let n): "Flight evacuated \(n) people"
                    }
                let advice = switch outcome {
                case .failed: "You need five consecutive successful uncrewed flights before passengers can board again."
                case .unmanned: "After five consecutive uncrewed successes, the next successful flight can carry passengers."
                case .evacuation: "Check whether the remaining workforce can keep essential services running."
                }
                entry = Notice(day: day, text: text, point: p, detail: advice)
            case .evacuationComplete(let day, let total):
                entry = Notice(day: day, text: "Everyone has left. \(total) evacuated.")
            }
            entries.append(entry)
        }
        log.append(contentsOf: entries)
        if announceNew { announce(entries) }
        eventCount = city.events.count
        if log.count > 250 { log.removeFirst(log.count - 250) }
    }

    func togglePause() {
        if city.clock.isManuallyPaused { city.clock.resume() } else { city.clock.pause() }
        previous = nil
    }

    func speed(_ value: SimulationClock.Speed) {
        city.clock.selectSpeed(value)
        previous = nil
    }

    func present(_ item: Dialog, at site: Position? = nil) {
        guard !showsGuidedTour else { return }
        cancelBuildingDrag()
        guard dialog == nil, announcements.isEmpty else { return }
        inspection = nil
        clearDemolitionPreview()
        actionSite = site
        city.clock.suspend(for: item == .trade ? .tradeConfiguration : .blockingDialog)
        previous = nil
        message = nil
        dialog = item
    }

    func dismiss() {
        guard let dialog else { return }
        if dialog == .classicTiles {
            classicDownloadTask?.cancel()
            classicDownloadTask = nil
            isDownloadingClassicTiles = false
        }
        city.clock.endSuspension(for: dialog == .trade ? .tradeConfiguration : .blockingDialog)
        previous = nil
        self.dialog = nil
        actionSite = nil
        removal = nil
        message = nil
        showGuidedTourIfReady()
    }

    func replace(with incoming: CitySession) {
        cancelBuildingDrag()
        dismiss()
        acknowledgeAnnouncements()
        session = incoming
        #if os(macOS)
            // A different city can have the same name and month.
            reportRevision &+= 1
        #endif
        clearDemolitionPreview()
        updateUnhousedWarning(wasVisible: false)
        inspectAfterRoute = false
        savedCity = incoming.city
        tool = .inspect
        inspection = nil
        hover = nil
        layer = city.powerOverlayActive ? .power : .normal
        // The map view survives a load, so the system need not send another resize.
        let viewport = camera.size
        camera = Camera(focus: session.focus)
        camera.size = viewport
        camera.constrain()
        eventCount = 0
        log = []
        collectEvents(announceNew: false)
        note("Opened \(session.name)")
        previous = nil
        autosave()
    }

    func choose(_ newTool: Tool) {
        inspection = nil
        clearDemolitionPreview()
        cancelBuildingDrag()
        if city.routePreview != nil { cancelRoute() }
        tool = newTool
        hover = nil
    }

    func jumpTo(_ point: Position) {
        guard point.isOnMap else { return }
        choose(.inspect)
        camera.center(on: point)
    }

    func beginInspection(at point: Position, anchor: CGPoint) {
        guard active, tool == .inspect, dialog == nil, point.isOnMap else { return }
        inspection = TileInspection(point: point, anchor: anchor)
    }

    func siteAction(at point: Position) -> Dialog? {
        guard let building = city.world.building(at: point) else { return nil }
        if building.kind == .market || building.kind == .port { return .trade }
        if building.rocket?.stage == .ready { return .launch }
        return nil
    }

    func openSiteAction(at point: Position) {
        guard tool == .inspect, let action = siteAction(at: point) else { return }
        present(action, at: point)
    }

    func canShow(_ layer: Layer) -> Bool {
        layer != .coal || city.world.isSurveyed
    }

    func requestCoalSurvey() {
        guard !city.world.isSurveyed else { return }
        present(.survey)
    }

    func show(_ newLayer: Layer) {
        guard canShow(newLayer) else { return }
        layer = newLayer
        city.setPowerOverlay(mainMap: layer == .power, overview: layer == .power)
    }

    func cancelRoute() {
        let returnToInspect = inspectAfterRoute
        inspectAfterRoute = false
        city.cancelRoute()
        if returnToInspect { choose(.inspect) }
        previous = nil
    }

    func plan(_ path: [Position]) {
        guard case .build(let kind) = tool, kind.supportsDragRoute else { return }
        do { try city.planRoute(kind, along: path, overwrite: overwrite) } catch { note(error.reason) }
    }

    func plan(from start: Position, to end: Position) {
        guard case .build(let kind) = tool, kind.supportsDragRoute else { return }
        plan(Camera.route(from: start, to: end, allowsTurns: kind.isTransport))
    }

    func planSidebarRoute(_ kind: BuildingKind, at point: Position) {
        choose(.build(kind))
        inspectAfterRoute = true
        plan([point])
        guard city.routePreview?.canConfirm == true else {
            if let obstruction = city.routePreview?.obstruction { note(obstruction.reason) }
            cancelRoute()
            return
        }
    }

    func confirm() {
        do { try city.confirmRoute() } catch { note(error.reason) }
        if inspectAfterRoute { cancelRoute() }
        previous = nil
    }

    func place(_ quote: Placement) {
        do {
            try city.commit(quote)
            note("Built \(quote.kind.title) for \(quote.cost.formatted())", at: quote.origin)
        } catch { note(error.reason) }
    }

    func placeAfterDrag(_ kind: BuildingKind, at point: Position, startingPrice: Int) {
        do {
            let current = try city.preview(kind, at: point)
            // Whole-credit increases above one quarter of the original price require a new drag.
            if current.cost - startingPrice > startingPrice / 4 {
                present(.quoteChanged)
                message = "The price for \(kind.title) rose from \(startingPrice.formatted()) to \(current.cost.formatted()). Drag it again to build at the new price."
            } else {
                place(current)
            }
        } catch { note(error.reason) }
    }

    func previewDemolition(from start: Position, through end: Position) {
        guard tool == .demolish, dialog == nil else { return }
        demolitionPreview = try? city.previewDemolition(from: start, through: end)
        hover = nil
    }

    func clearDemolitionPreview() {
        if demolitionPreview != nil { demolitionPreview = nil }
    }

    func demolish(_ point: Position, through end: Position? = nil) {
        guard dialog == nil else { return }
        let end = end ?? point
        let preview = demolitionPreview
        clearDemolitionPreview()
        do {
            let quote: DemolitionSelection
            if let preview, preview.start == point, preview.end == end {
                quote = preview
            } else {
                quote = try city.previewDemolition(from: point, through: end)
            }
            if quote.requiresConfirmation {
                removal = quote
                present(.remove, at: point)
            } else {
                try city.commit(quote)
                collectEvents()
            }
        } catch { note(error.reason) }
    }

    var removalFee: Int { removal?.cost ?? 0 }
    var removalCount: Int { removal?.sites.count ?? 0 }

    func acceptDialog() {
        switch dialog {
        case .remove:
            guard let removal else { return }
            do {
                try city.commit(removal, confirmed: true)
            } catch { note(error.reason) }
        case .survey:
            city.surveyCoal()
            show(.coal)
        case .launch:
            if let actionSite { _ = city.launch(at: actionSite) }
        default: break
        }
        collectEvents()
        dismiss()
    }

    // Mac reads the signed capability. iPad builds opt in with the provisioned container ID.
    private var cloudContainer: String? {
        #if os(iOS)
            return Bundle.main.object(forInfoDictionaryKey: "LinCityCloudContainer") as? String
        #else
            guard let task = SecTaskCreateFromSelf(nil),
                let services = SecTaskCopyValueForEntitlement(
                    task, "com.apple.developer.icloud-services" as CFString, nil) as? [String],
                services.contains("CloudKit"),
                let identifiers = SecTaskCopyValueForEntitlement(
                    task, "com.apple.developer.icloud-container-identifiers" as CFString, nil) as? [String]
            else { return nil }
            return identifiers.first
        #endif
    }

    func monitorLibrary() async {
        do {
            let root = Self.storageRoot.appending(path: "Cities")
            #if os(iOS)
                let device = UIDevice.current.name
            #else
                let device = Host.current().localizedName ?? "Mac"
            #endif
            let store: CityLibrary
            if Self.testSession == nil, let container = cloudContainer {
                let defaults = UserDefaults.standard
                let verified = try? await CityLibrary.currentAccount(containerID: container)
                if let verified { defaults.set(verified, forKey: container) }
                if let account = verified ?? defaults.string(forKey: container) {
                    store = try await CityLibrary.open(
                        root: root, containerID: container, account: account, device: device)
                } else {
                    store = try CityLibrary.local(root: root, device: device)
                }
            } else {
                store = try CityLibrary.local(root: root, device: device)
            }
            library = store
            for await update in await store.updates() {
                let incoming = update.alternatives(to: session)
                if !incoming.isEmpty && status?.alternatives(to: session) != incoming {
                    note("Another version is available in Saved Cities.")
                }
                status = update
            }
        } catch { note(error.localizedDescription) }
    }

    func save(name: String, thenOpen next: UUID? = nil) async {
        guard let library else { return }
        working = true
        defer { working = false }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = session.revision
        // A different name starts an independent save point, preserving the old one.
        var copy = CitySession(name: title, city: city, revision: title == base?.name ? base : nil)
        copy.focus = camera.focus
        do {
            let snapshot = try SimulationSnapshot(city)
            session = try await library.save(copy)
            savedCity = snapshot.simulation
            if let next, next != base?.id {
                autosave()
                replace(with: try await library.open(next))
                return
            }
            dismiss()
            note(status?.isLocalOnly == true ? "Saved on this device" : "Saved locally. Waiting for iCloud.")
            autosave()
        } catch { message = error.localizedDescription }
    }

    func open(_ id: UUID) async {
        guard let library else { return }
        working = true
        defer { working = false }
        do { replace(with: try await library.open(id)) } catch { message = error.localizedDescription }
    }

    func deleteCitySaves(_ id: UUID, earlierVersions: Set<UUID>? = nil) async -> Bool {
        guard let library, !working else { return false }
        working = true
        defer { working = false }
        do {
            if let earlierVersions {
                try await library.deleteEarlierVersions(of: id, revisions: earlierVersions)
            } else {
                try await library.delete(id)
            }
            status = await library.state
            message = nil
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }
}
