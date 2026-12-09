import CitySimulation
import CityStorage
import SwiftUI

/// A device-local continuation. It never creates a revision in the named library.
private struct ResumeState: Codable {
    let version: Int
    let snapshot: SimulationSnapshot
    let name: String
    let base: CityRevision?
    let changed: Bool
    let center: CGPoint
    let scale: CGFloat
    let tool: Tool
    let layer: Layer
    let dashboards: [Dashboard]?
    let legendHidden: Bool?
    let transitResource: Commodity?
    let left, right, overwrite, logExpanded: Bool
    let log: [Notice]
    let announcements: [Notice]?
    let route: [Position]?
    let inspectAfterRoute: Bool?
    let showsUnhousedWarning: Bool?
    #if os(macOS)
        let overviewExpanded: Bool?
    #else
        let panelOrigins: [Dashboard: CGPoint]?
        let selectedGroup: String?
    #endif

    init(_ game: Game) throws {
        version = 1
        snapshot = try SimulationSnapshot(game.city)
        name = game.session.name
        base = game.session.revision
        changed = snapshot.simulation != game.savedCity
        center = game.camera.center
        scale = game.camera.scale
        tool = game.tool
        layer = game.layer
        dashboards = game.dashboards
        legendHidden = game.legendHidden
        transitResource = game.transitResource
        left = game.left
        right = game.right
        overwrite = game.overwrite
        logExpanded = game.logExpanded
        log = game.log
        announcements = game.announcements
        route = game.city.routePreview?.requested
        inspectAfterRoute = game.inspectAfterRoute
        showsUnhousedWarning = game.showsUnhousedWarning
        #if os(macOS)
            overviewExpanded = game.overviewExpanded
        #else
            panelOrigins = game.panelOrigins
            selectedGroup = game.selectedGroup
        #endif
    }

    func restore(_ game: Game) throws {
        guard version == 1, (0...100).contains(center.x), (0...100).contains(center.y),
            (0...100).contains(scale), !name.isEmpty
        else { throw SaveError.invalidSave }
        var city = snapshot.simulation
        if let route {
            guard case .build(let kind) = tool else { throw SaveError.invalidSave }
            try city.planRoute(kind, along: route, overwrite: overwrite)
        }
        var session = CitySession(name: name, city: city, revision: base)
        game.camera.center = center
        game.camera.scale = scale
        session.focus = game.camera.focus
        game.session = session
        game.updateUnhousedWarning(wasVisible: showsUnhousedWarning ?? false)
        game.savedCity = changed ? nil : snapshot.simulation
        game.tool = tool
        game.layer = layer
        game.legendHidden = legendHidden ?? false
        if let dashboards { game.dashboards = dashboards }
        game.transitResource = transitResource ?? .ore
        game.left = left
        game.right = right
        game.overwrite = overwrite
        game.logExpanded = logExpanded
        game.log = log
        game.announce(announcements ?? [])
        game.eventCount = city.events.count
        game.inspectAfterRoute = route != nil && inspectAfterRoute == true
        #if os(macOS)
            game.overviewExpanded = overviewExpanded ?? true
        #else
            game.panelOrigins = panelOrigins ?? [:]
            game.selectedGroup = selectedGroup
        #endif
    }
}

extension Game {
    static var testSession: UUID? {
        ProcessInfo.processInfo.environment["LinCityTestSession"].flatMap(UUID.init(uuidString:))
    }

    static var storageRoot: URL {
        if let testSession { return URL.temporaryDirectory.appending(path: testSession.uuidString) }
        return URL.applicationSupportDirectory.appending(path: "LinCity")
    }

    static func running() -> Game {
        // Hosted tests and each UI test must leave the player's city alone.
        if ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil { return Game() }
        let game = Game(resumeURL: storageRoot.appending(path: "Resume.plist"))
        if let testSession {
            if ProcessInfo.processInfo.environment["LinCityTestGuidedTour"] == "1",
                let preferences = UserDefaults(suiteName: "LinCity.GuidedTourTests.\(testSession.uuidString)") {
                game.prepareGuidedTour(from: preferences)
            }
        } else {
            game.restoreTileSetPreference()
            game.prepareGuidedTour()
        }
        return game
    }

    func restoreSession() {
        guard let resumeURL else { return }
        do {
            let data = try Data(contentsOf: resumeURL)
            try PropertyListDecoder().decode(ResumeState.self, from: data).restore(self)
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            // Keep an unreadable file available for recovery, including newer formats.
            do {
                try FileManager.default.moveItem(
                    at: resumeURL, to: resumeURL.deletingLastPathComponent().appending(path: "Recovery-\(UUID()).plist"))
            } catch {
                self.resumeURL = nil
            }
            note("Could not resume the last session. \(error.localizedDescription)")
        }
    }

    func autosave() {
        guard let resumeURL else { return }
        do {
            let state = try ResumeState(self)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try FileManager.default.createDirectory(
                at: resumeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Finish the atomic replacement before the OS can suspend or terminate us.
            try encoder.encode(state).write(to: resumeURL, options: .atomic)
        } catch {
            note("Autosave failed. \(error.localizedDescription)")
        }
    }

    func changePhase(_ phase: ScenePhase) {
        active = phase == .active
        if !active { autosave() }
    }
}

struct SessionLifecycle: ViewModifier {
    let game: Game
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onChange(of: phase, initial: true) { _, value in game.changePhase(value) }
            .onDisappear { game.changePhase(.background) }
            #if os(macOS)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    game.changePhase(.background)
                }
            #endif
    }
}
