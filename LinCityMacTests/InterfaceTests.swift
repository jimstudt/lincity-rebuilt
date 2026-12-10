import CityStorage
import SwiftUI
import Testing

@testable import CitySimulation
@testable import LinCity

@MainActor struct InterfaceTests {
    @Test("The first-run tour suspends play and saves its completion")
    func guidedTourPreference() throws {
        let name = "LinCity.GuidedTourTests.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: name))
        defer { preferences.removePersistentDomain(forName: name) }
        let game = Game(seed: 17)
        game.togglePause()
        #expect(!game.city.clock.isPaused)

        game.prepareGuidedTour(from: preferences)
        #expect(game.showsGuidedTour)
        #expect(game.city.clock.isPaused && !game.city.clock.isManuallyPaused)
        game.finishGuidedTour()
        #expect(!game.showsGuidedTour && !game.city.clock.isPaused)

        let reopened = Game(seed: 17)
        reopened.prepareGuidedTour(from: preferences)
        #expect(!reopened.showsGuidedTour)
        #expect(reopened.city.clock.isManuallyPaused)
    }

    #if DEBUG
    @Test("Testing technology updates the normal notices and autosave")
    func testingTechnology() {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let game = Game(seed: 17, resumeURL: file)
        game.city.technology = Technology(level: 399_000)
        game.unlockNextTestingTechnology()
        #expect(game.city.technology.level == 400_000)
        #expect(game.log.contains { $0.text.hasPrefix("Monuments stop producing research") })
        game.unlockNextTestingTechnology()
        #expect(game.city.technology.level == 450_000)
        #expect(game.log.contains { $0.text.hasPrefix("Unlocked modern windmills") })
        let restored = Game(resumeURL: file)
        #expect(restored.city == game.city)
        #expect(!restored.announcements.isEmpty)
        #expect(restored.announcements.map(\.text) == game.announcements.map(\.text))
        restored.acknowledgeAnnouncements()
        #expect(restored.city.clock.isManuallyPaused)
    }

    @Test("Test credits survive autosave")
    func testingCredits() {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let game = Game(seed: 17, resumeURL: file)
        let balance = game.city.treasury
        game.addTestingCredits()
        #expect(game.city.treasury == balance + 1_000_000)
        #expect(game.hasProgress)
        let restored = Game(resumeURL: file)
        #expect(restored.city.treasury == balance + 1_000_000)
    }
    #endif

    @Test("The transit capacity layer and resource survive autosave")
    func transitCapacityAutosave() {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let game = Game(seed: 17, resumeURL: file)
        game.show(.transitCapacity)
        game.transitResource = .waste
        game.autosave()
        let restored = Game(resumeURL: file)
        #expect(restored.layer == .transitCapacity && restored.transitResource == .waste)
    }

    @Test("Canceling the coal survey preserves the treasury and map layer")
    func coalSurveyConfirmation() {
        let game = Game(seed: 17)
        game.show(.pollution)
        let balance = game.city.treasury
        #expect(balance < 1_000_000)
        #expect(!game.canShow(.coal))
        game.show(.coal)
        #expect(game.dialog == nil && game.layer == .pollution)

        game.requestCoalSurvey()
        #expect(game.dialog == .survey)
        #expect(game.layer == .pollution)
        #expect(game.city.treasury == balance)
        game.dismiss()
        #expect(game.dialog == nil)
        #expect(game.layer == .pollution)
        #expect(!game.city.world.isSurveyed)
        #expect(game.city.treasury == balance)

        game.requestCoalSurvey()
        #expect(game.dialog == .survey)
        game.acceptDialog()
        #expect(game.dialog == nil)
        #expect(game.layer == .coal)
        #expect(game.city.world.isSurveyed)
        #expect(game.city.treasury == balance - 1_000_000)

        #expect(game.canShow(.coal))
        game.requestCoalSurvey()
        #expect(game.dialog == nil)
        game.show(.normal)
        game.show(.coal)
        #expect(game.dialog == nil)
        #expect(game.layer == .coal)
        #expect(game.city.treasury == balance - 1_000_000)
    }

    @Test("Bundled defaults provide all sprites and support optional fallback for another tile set")
    func tileSetFallback() throws {
        #expect(Bundle.main.url(forResource: "OriginalTiles", withExtension: nil) == nil)
        let bundled = try #require(Bundle.main.url(forResource: "DefaultTiles", withExtension: nil))
        let reference = try Tiles.defaultTiles.get()
        let files = FileManager.default
        let defaults = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: defaults, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: defaults) }

        let replacement = defaults.appendingPathComponent("farm0.png")
        try files.copyItem(at: bundled.appendingPathComponent("farm8.png"), to: replacement)
        let tiles = try PNGTileSet(directory: defaults, fallbackDirectory: bundled)
        #expect(tiles["farm0"]?.rgba == reference["farm8"]?.rgba)
        #expect(tiles["farm0"]?.rgba != reference["farm0"]?.rgba)
        #expect(tiles["green"]?.rgba == reference["green"]?.rgba)

        try files.removeItem(at: replacement)
        try files.copyItem(at: bundled.appendingPathComponent("green.png"), to: replacement)
        do {
            _ = try PNGTileSet(directory: defaults, fallbackDirectory: bundled)
            Issue.record("A replacement with the wrong dimensions must fail to load")
        } catch TileSetError.wrongSize(let name, let expected, let width, let height) {
            #expect(name == "farm0" && expected == 64 && width == 16 && height == 16)
        }
    }

    @Test("A81 · All construction choices have artwork and visible requirements")
    func palette() throws {
        let game = Game(seed: 17)
        let tiles = try Tiles.defaultTiles.get()
        let choices = BuildingKind.categories.flatMap(\.kinds)
        #expect(choices.count == BuildingKind.allCases.count)
        #expect(Set(choices) == Set(BuildingKind.allCases))
        for kind in choices {
            #expect(tiles[kind.tile] != nil, "Missing \(kind.tile)")
            #expect(!kind.title.isEmpty && !kind.hint.isEmpty)
        }
        let modern = BuildingKind.modernWindmillTechnology
        let traditionalTile = BuildingKind.windmill.constructionTile(at: modern - 1)
        let modernTile = BuildingKind.windmill.constructionTile(at: modern)
        #expect(traditionalTile == "windmill1w" && tiles[traditionalTile] != nil)
        #expect(modernTile == "windmill1g" && tiles[modernTile] != nil)
        #expect(game.city.availableTools.contains(.farm))
        #expect(!game.city.availableTools.contains(.rocketPad))
        #expect(BuildingKind.rocketPad.rules.unlock == 750)
    }

    @Test("A31, A79 · The same transform aligns hit testing, zoom, sidebar resizing and farm selection")
    func camera() throws {
        let game = Game(seed: 17)
        let farm = try #require(game.city.world.buildings.values.first { $0.kind == .farm })
        game.camera.center(on: farm.origin)
        game.camera.size = CGSize(width: 630, height: 550)
        let point = CGPoint(x: 350, y: 300)
        let original = game.camera.world(point)
        game.camera.zoom(1.6, at: point)
        #expect(abs(game.camera.world(point).x - original.x) < 0.00001)
        #expect(abs(game.camera.world(point).y - original.y) < 0.00001)
        game.camera.move(x: 15, y: 25)
        game.show(.pollution)
        let focus = game.camera.center
        for width in [630, 862, 1147, 915] {
            game.camera.size.width = CGFloat(width)
            for p in farm.footprint {
                let r = game.camera.rect(p)
                let hit = try #require(game.camera.position(CGPoint(x: r.midX, y: r.midY)))
                #expect(hit == p)
                game.beginInspection(at: hit, anchor: CGPoint(x: r.midX, y: r.midY))
                #expect(game.inspection?.point == hit)
                #expect(game.city.world.building(at: hit)?.origin == farm.origin)
                #expect(game.layer == .pollution && game.camera.center == focus)
            }
        }
        game.camera.zoom(0)
        #expect(game.camera.center == CGPoint(x: 50, y: 50))
        #expect(game.camera.position(.zero) == nil)
    }

    @Test("A36, A72, A73, A82 · Timers ignore dialogs, nested help and trade editing")
    func time() async throws {
        let game = Game(seed: 17)
        let market = try #require(game.city.world.markets.first)
        let time = ContinuousClock.now
        game.speed(.medium)
        await game.tick(time)
        await game.tick(time + .milliseconds(100))
        #expect(game.city.day == 6)
        game.present(.trade, at: market)
        game.city.clock.suspend(for: .blockingDialog)
        await game.tick(time + .seconds(30))
        game.city.clock.endSuspension(for: .blockingDialog)
        #expect(game.city.clock.isPaused)
        _ = game.city.setTrade(.exchange, for: .coal, enabled: false, at: market)
        game.dismiss()
        await game.tick(time + .seconds(60))
        #expect(game.city.day == 6 && !game.city.clock.isPaused)
        #expect(game.city.world.building(at: market)?.exchange.contains(.coal) == false)
        game.togglePause()
        game.present(.trade, at: market)
        game.dismiss()
        await game.tick(time + .seconds(90))
        #expect(game.city.clock.isManuallyPaused && game.city.day == 6)
        game.togglePause()
        #expect(game.city.clock.speed == .medium)
    }

    @Test("A31, A32 · Dragging a blocked route pauses and commits only after confirmation")
    func route() throws {
        let game = Game(seed: 17)
        let first = try #require(
            World.positions.first { p in
                p.x < 95
                    && (0...3).allSatisfy {
                        (try? game.city.preview(.track, at: Position(p.x + $0, p.y))) != nil
                            && game.city.world.building(at: Position(p.x + $0, p.y)) == nil
                    }
            })
        let last = Position(first.x + 3, first.y)
        try game.city.build(.water, at: last)
        game.togglePause()
        game.choose(.build(.track))
        game.plan(Camera.route(from: first, to: last))
        #expect(game.city.routePreview?.segments.count == 3)
        #expect(game.city.routePreview?.blockedPosition == last)
        #expect(game.city.clock.isPaused && game.city.world.building(at: first) == nil)
        game.confirm()
        #expect(!game.city.clock.isPaused && game.city.world.building(at: first)?.kind == .track)
        #expect(game.city.world.cell(at: last)?.terrain == .water)
    }

    @Test("Power line and park drags snap to one axis and return to Inspect after a sidebar build",
          arguments: [BuildingKind.powerLine, .park])
    func straightRouteDrags(kind: BuildingKind) throws {
        let game = Game(seed: 17)
        game.city.world = World()
        game.city.technology = Technology(level: 200_000)
        game.city.treasury = 100_000
        let start = Position(20, 20)
        game.planSidebarRoute(kind, at: start)
        game.plan(from: start, to: Position(16, 22))
        #expect(game.city.routePreview?.segments.map(\.position) == stride(from: 20, through: 16, by: -1).map {
            Position($0, 20)
        })
        game.plan(from: start, to: Position(21, 24))
        #expect(game.city.routePreview?.segments.map(\.position) == (20...24).map { Position(20, $0) })
        game.confirm()
        #expect(game.tool == .inspect && game.city.routePreview == nil)
        #expect(game.city.world.buildings[Position(20, 24)]?.kind == kind)
        #expect(game.city.world.buildings[Position(21, 24)] == nil)
    }

    @Test("A36, A48 · The Mac save sheet retains paused edits, focus and layers")
    func save() async throws {
        let game = Game(seed: 17)
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        game.library = try CityLibrary.local(root: root, device: "Mac")
        game.camera.size = CGSize(width: 720, height: 600)
        game.show(.power)
        game.present(.save)
        await game.save(name: "Seaside")
        let revision = try #require(game.session.revision)
        let original = game.city
        game.togglePause()
        game.show(.normal)
        game.present(.library)
        await game.open(revision.id)
        #expect(game.city == original)
        #expect(game.layer == .power && game.city.clock.isManuallyPaused)
        #expect(game.session.name == "Seaside")
        #expect(game.camera.size == CGSize(width: 720, height: 600))
        #expect(game.camera.position(CGPoint(x: 360, y: 300)) == game.session.focus)
    }
}

extension InterfaceTests {
    @Test("Every connection pattern resolves to a bundled sprite")
    func connections() throws {
        let tiles = try Tiles.defaultTiles.get()
        for mask in 0..<16 {
            for kind in [BuildingKind.track, .rail, .road] {
                #expect(tiles[kind.rawValue + Connections.transport[mask]] != nil)
            }
            #expect(tiles["powerl" + Connections.power[mask] + "l"] != nil)
            #expect(tiles["water" + Connections.water[mask]] != nil)
        }
    }
}

extension InterfaceTests {
    @Test("A72 · City news freezes an active fire with no catch-up on dismissal")
    func firePause() async throws {
        let game = Game(seed: 17)
        let p = try #require(game.city.world.markets.first)
        game.city.ignite(at: p)
        game.speed(.fast)
        let t = ContinuousClock.now
        await game.tick(t)
        game.collectEvents()
        #expect(game.announcements.count == 1)
        #expect(game.announcements.first?.point == p)
        #expect(game.city.clock.isPaused)
        await game.tick(t + .seconds(30))
        #expect(game.city.day == 0)
        #expect(game.city.world.fires[p]?.remainingGrace == .seconds(15))
        game.acknowledgeAnnouncements()
        await game.tick(t + .seconds(31))
        await game.tick(t + .seconds(31) + .milliseconds(10))
        #expect(game.city.day == 12)
        #expect(game.city.world.fires[p]?.remainingGrace == .milliseconds(14_990))
    }

    @Test("A31, A36, A82 · Native pointer drag pans, click builds and a held click inspects")
    func pointer() async throws {
        let game = Game(seed: 17)
        let map = MapView(game: game)
        let frame = CGRect(x: 0, y: 0, width: 600, height: 500)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = map
        game.camera.size = frame.size
        let p = try #require(
            World.positions.first { p in
                p.x > 15 && p.x < 85 && p.y > 15 && p.y < 85
                    && (try? game.city.preview(.market, at: p)) != nil
            })
        game.camera.center(on: p)
        game.choose(.build(.market))
        func event(_ type: NSEvent.EventType, x: CGFloat) throws -> NSEvent {
            let location = map.convert(CGPoint(x: x, y: 250), to: nil)
            return try #require(
                NSEvent.mouseEvent(
                    with: type, location: location, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1,
                    pressure: 1))
        }
        map.mouseDown(with: try event(.leftMouseDown, x: 300))
        map.mouseDragged(with: try event(.leftMouseDragged, x: 360))
        map.mouseUp(with: try event(.leftMouseUp, x: 360))
        #expect(game.city.world.building(at: p) == nil && game.city.treasury == 0)
        #expect(game.camera.focus != p)
        map.mouseDown(with: try event(.leftMouseDown, x: 360))
        game.city.technology = Technology(level: 10_000)
        map.mouseUp(with: try event(.leftMouseUp, x: 360))
        #expect(game.city.world.building(at: p)?.kind == .market)
        #expect(game.city.treasury == -125 && game.city.day == 0)
        game.choose(.inspect)
        map.mouseDown(with: try event(.leftMouseDown, x: 390))
        // The hold timer and this test both share the main actor with other AppKit work.
        let deadline = ContinuousClock.now + .seconds(15)
        while game.inspection == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(game.inspection?.point == Position(p.x + 1, p.y))
        map.mouseUp(with: try event(.leftMouseUp, x: 390))
        #expect(game.inspection == nil && game.dialog == nil)
        map.mouseDown(with: try event(.leftMouseDown, x: 390))
        map.mouseUp(with: try event(.leftMouseUp, x: 390))
        #expect(game.actionSite == Position(p.x + 1, p.y) && game.dialog == .trade)
        let site = try #require(game.actionSite)
        let binding = GameSheet(game: game, dialog: .trade).trade(.exchange, .coal, site)
        binding.wrappedValue = false
        game.dismiss()
        #expect(!binding.wrappedValue && game.city.clock.isManuallyPaused)
    }
}

extension InterfaceTests {
    @Test("Speed multipliers use the clock’s saved durations")
    func speedMultiplierLabels() throws {
        var clock = SimulationClock()
        #expect(SimulationClock.Speed.allCases.map { clock.speedMultiplierLabel(for: $0) } == ["1×", "3×", "60×"])
        try clock.setYearDuration(.seconds(100), for: .slow)
        try clock.setYearDuration(.seconds(25), for: .medium)
        #expect(SimulationClock.Speed.allCases.map { clock.speedMultiplierLabel(for: $0) } == ["1×", "4×", "100×"])
    }

    @Test(
        "A36 · Each speed delivers the same 100 steps as the simulation clock",
        arguments: SimulationClock.Speed.allCases)
    func pacing(_ speed: SimulationClock.Speed) async {
        let game = Game(seed: 17)
        game.speed(speed)
        let start = ContinuousClock.now
        await game.tick(start)
        var expected = game.city
        let interval = game.city.clock.yearDuration(for: speed) / 12 + Duration.nanoseconds(1)
        for i in 1...100 {
            await game.tick(start + interval * i / 100)
        }
        expected.advance(by: interval)
        #expect(game.city.day == 100 && game.city == expected)
    }
}

extension InterfaceTests {
    @Test("First technology milestones announce monument and windmill changes once")
    func technologyMilestoneNotices() async {
        let game = Game(seed: 17)
        game.city.technology = Technology(level: 399_999)
        game.togglePause()
        let start = ContinuousClock.now
        await game.tick(start)
        await game.tick(start + .milliseconds(10)) { snapshot, _ in
            var next = snapshot
            next.technology.addResearch(1)
            return next
        }
        #expect(game.log.filter { $0.text.hasPrefix("Monuments stop producing research") }.count == 1)
        #expect(!game.log.contains { $0.text.hasPrefix("Unlocked modern windmills") })

        game.acknowledgeAnnouncements()
        await game.tick(start + .milliseconds(19))
        await game.tick(start + .milliseconds(20)) { snapshot, _ in
            var next = snapshot
            next.technology.addResearch(50_000)
            return next
        }
        #expect(game.log.filter { $0.text.hasPrefix("Unlocked modern windmills") }.count == 1)

        game.acknowledgeAnnouncements()
        await game.tick(start + .milliseconds(29))
        await game.tick(start + .milliseconds(30)) { snapshot, _ in
            var next = snapshot
            next.technology.closeMonth(populationSum: 0)
            return next
        }
        #expect(game.city.technology.level < BuildingKind.modernWindmillTechnology)
        await game.tick(start + .milliseconds(40)) { snapshot, _ in
            var next = snapshot
            next.technology.addResearch(1_000)
            return next
        }
        #expect(game.city.technology.level >= BuildingKind.modernWindmillTechnology)
        #expect(game.log.filter { $0.text.hasPrefix("Unlocked modern windmills") }.count == 1)
    }

    @Test("An in-flight update cannot undo a city edit, pause or replacement")
    func supersededUpdate() async throws {
        let game = Game(seed: 17)
        let market = try #require(game.city.world.markets.first)
        game.speed(.fast)
        let start = ContinuousClock.now
        await game.tick(start)
        await game.tick(start + .milliseconds(10)) { snapshot, elapsed in
            await MainActor.run {
                _ = game.city.setTrade(.exchange, for: .coal, enabled: false, at: market)
            }
            return await Game.advance(snapshot, by: elapsed)
        }
        #expect(game.city.day == 0)
        #expect(game.city.world.buildings[market]?.exchange.contains(.coal) == false)

        await game.tick(start + .milliseconds(20)) { snapshot, elapsed in
            await game.togglePause()
            return await Game.advance(snapshot, by: elapsed)
        }
        #expect(game.city.clock.isManuallyPaused && game.city.day == 0)

        game.togglePause()
        await game.tick(start + .seconds(1))
        let replacement = CitySession(name: "Replacement", city: Simulation(seed: 99))
        await game.tick(start + .seconds(1) + .milliseconds(10)) { snapshot, elapsed in
            await game.replace(with: replacement)
            return await Game.advance(snapshot, by: elapsed)
        }
        #expect(game.city == replacement.city)
    }

    @Test("Inspection stays interactive and a second tick cannot queue more work")
    func inspectionDuringUpdate() async {
        let game = Game(seed: 17)
        game.speed(.fast)
        let start = ContinuousClock.now
        await game.tick(start)
        let focus = Position(45, 45)
        await game.tick(start + .milliseconds(10)) { snapshot, elapsed in
            await game.beginInspection(at: focus, anchor: .zero)
            await game.tick(start + .milliseconds(15))
            return await Game.advance(snapshot, by: elapsed)
        }
        #expect(game.inspection?.point == focus)
        #expect(game.city.day == 12)
    }
}

extension InterfaceTests {
    @Test("A31 · A pinch through the whole-world limit retains the original off-center anchor")
    func touchZoom() {
        var camera = Camera(focus: Position(24, 32))
        camera.size = CGSize(width: 900, height: 750)
        let original = camera.center
        let midpoint = CGPoint(x: 350, y: 405)
        let left = CGPoint(x: 150, y: 405)
        let right = CGPoint(x: 550, y: 405)
        let anchor = camera.world(midpoint)
        let pinch = Camera.Pinch(camera: camera, first: left, second: right)
        for distance: CGFloat in [180, 100, 50, 23, 70, 175, 200] {
            pinch.update(
                &camera, first: CGPoint(x: 350 - distance, y: 405),
                second: CGPoint(x: 350 + distance, y: 405))
            #expect(abs(camera.world(midpoint).x - anchor.x) < 0.000001)
            #expect(abs(camera.world(midpoint).y - anchor.y) < 0.000001)
            #expect(camera.cellSize == max(camera.minimum, Camera.normalScale * distance / 200))
        }
        #expect(abs(camera.center.x - original.x) < 0.000001)
        #expect(abs(camera.center.y - original.y) < 0.000001)
        pinch.update(&camera, first: CGPoint(x: 150, y: 435), second: CGPoint(x: 550, y: 435))
        #expect(abs(camera.center.y - original.y + 1) < 0.000001)
        camera.zoom(0)
        let point = CGPoint(x: 90, y: 34)
        let target = camera.world(point)
        camera.resetZoom(at: point)
        #expect(camera.center == target && camera.scale == Camera.normalScale)
    }
}

extension InterfaceTests {
    @Test("A31 · Trackpad pinch uses cumulative magnification around the pointer")
    func trackpadZoom() {
        var camera = Camera(focus: Position(35, 60))
        camera.size = CGSize(width: 900, height: 740)
        let pointer = CGPoint(x: 540, y: 260)
        let anchor = camera.world(pointer)
        let start = camera.center
        let pinch = Camera.Pinch(camera: camera, at: pointer)
        for scale: CGFloat in [1.1, 1.2, 0.8, 0.1, 0.5, 1] {
            pinch.update(&camera, magnification: scale, at: pointer)
            #expect(camera.cellSize == max(camera.minimum, Camera.normalScale * scale))
            #expect(abs(camera.world(pointer).x - anchor.x) < 0.000001)
            #expect(abs(camera.world(pointer).y - anchor.y) < 0.000001)
        }
        #expect(camera.center == start)
    }
}

extension InterfaceTests {
    @Test(
        "A31 · Two-finger drag and trackpad scroll move the same distance at every zoom",
        arguments: [CGFloat(8), 30, 75])
    func panAtScale(_ scale: CGFloat) {
        var camera = Camera(focus: Position(45, 54))
        camera.size = CGSize(width: 900, height: 750)
        camera.scale = scale
        var trackpad = camera
        let a = CGPoint(x: 200, y: 210)
        let b = CGPoint(x: 350, y: 350)
        let anchor = camera.world(a)
        let pair = Camera.Pinch(camera: camera, first: a, second: b)
        let delta = CGPoint(x: 90, y: -60)
        let moved = CGPoint(x: a.x + delta.x, y: a.y + delta.y)
        pair.update(&camera, first: moved, second: CGPoint(x: b.x + delta.x, y: b.y + delta.y))
        trackpad.pan(by: CGPoint(x: 40, y: -25))
        trackpad.pan(by: CGPoint(x: 50, y: -35))
        for result in [camera, trackpad] {
            #expect(abs(result.world(moved).x - anchor.x) < 0.000001)
            #expect(abs(result.world(moved).y - anchor.y) < 0.000001)
            #expect(result.cellSize == scale)
        }
    }
}

extension InterfaceTests {
    @Test("Resume preserves the running clock, map and pending route without elapsed time away")
    func resumeState() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let game = Game(seed: 17, resumeURL: file)
        game.speed(.slow)
        game.city.advance(by: .milliseconds(73))
        game.camera.center = CGPoint(x: 35.375, y: 54.25)
        game.camera.scale = 47.5
        game.show(.pollution)
        game.legendHidden = true
        game.setDashboard(.people, open: false)
        game.left = false
        game.logExpanded = true
        game.choose(.build(.track))
        game.overwrite = true
        game.plan([Position(10, 10), Position(11, 10)])
        game.present(.reports)
        game.changePhase(.inactive)
        game.dismiss()
        let restored = Game(resumeURL: file)
        #expect(restored.city == game.city)
        #expect(restored.camera.center == game.camera.center && restored.camera.scale == 47.5)
        #expect(restored.layer == .pollution && restored.inspection == nil)
        #expect(restored.dashboards == [.resources] && restored.legendHidden)
        restored.show(.normal)
        #expect(!restored.legendHidden)
        #expect(!restored.left && restored.logExpanded)
        #expect(restored.log.map(\.text) == game.log.map(\.text))
        #expect(restored.tool == .build(.track) && restored.overwrite)
        #expect(restored.dialog == nil && restored.city.routePreview != nil)
        restored.cancelRoute()
        game.cancelRoute()
        #expect(!restored.city.clock.isPaused)
        await restored.tick(.now + .seconds(3600))
        #expect(restored.city == game.city)
        restored.city.step()
        game.city.step()
        #expect(restored.city == game.city)
    }

    @Test("Named save points survive autosave, update, cancel and discard, even for paused edits")
    func namedSavePoints() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "Resume.plist")
        let library = try CityLibrary.local(root: root, device: "Test")
        let game = Game(seed: 17, resumeURL: url)
        game.library = library
        game.present(.save)
        await game.save(name: "First")
        let first = try #require(game.session.revision)
        game.present(.save)
        await game.save(name: "Second")
        let second = try #require(game.session.revision)
        #expect(first.cityID != second.cityID)
        game.present(.library)
        #expect(!game.hasProgress)
        game.dismiss()
        let point = try #require(World.positions.first { (try? game.city.preview(.track, at: $0)) != nil })
        try game.city.build(.track, at: point)
        #expect(game.city.day == second.day && game.hasProgress)
        game.changePhase(.background)
        let resumed = Game(resumeURL: url)
        resumed.library = library
        #expect(resumed.session.revision == second && resumed.hasProgress)
        #expect(resumed.city == game.city)
        #expect(await library.history(of: second.cityID).count == 1)
        resumed.present(.library)
        resumed.dismiss()
        #expect(resumed.city == game.city && resumed.hasProgress)
        resumed.present(.library)
        await resumed.save(name: "Second", thenOpen: first.id)
        #expect(resumed.session.revision == first && !resumed.hasProgress)
        let updated = try #require(await library.state.current[second.cityID]?.first)
        #expect(updated.parents == [second.id])
        #expect(try await library.open(updated.id).city == game.city)
        try resumed.city.build(.track, at: point)
        resumed.present(.library)
        await resumed.open(second.id)
        #expect(await library.history(of: first.cityID).count == 1)
        let clean = Game(resumeURL: url)
        #expect(clean.session.revision == second && !clean.hasProgress)
        #expect(clean.city == resumed.city)
    }
}

extension InterfaceTests {
    @Test("Elapsed days use the first day, then the named save date, across autosave and restore")
    func unsavedDays() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "Resume.plist")
        let game = Game(seed: 17, resumeURL: url)
        game.library = try CityLibrary.local(root: root, device: "Test")
        #expect(game.lastSavedDay == 0 && game.unsavedDays == 0)
        game.togglePause()
        game.city.step()
        #expect(game.unsavedDays == 1)
        game.present(.save)
        await game.save(name: "Harbor")
        #expect(game.lastSavedDay == 1 && game.unsavedDays == 0)
        game.city.step()
        game.city.step()
        game.autosave()
        let restored = Game(resumeURL: url)
        #expect(restored.lastSavedDay == 1 && restored.unsavedDays == 2)
        restored.replace(with: CitySession(name: "New City", city: Simulation(seed: 42, start: .village)))
        #expect(restored.lastSavedDay == 0 && restored.unsavedDays == 0)
    }

    @Test("An unavailable named save cannot silently discard the active city")
    func unavailableSavePoint() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let game = Game(seed: 17, resumeURL: root.appending(path: "Resume.plist"))
        game.library = try CityLibrary.local(root: root, device: "Test")
        game.present(.save)
        await game.save(name: "Harbor")
        let base = try #require(game.session.revision)
        game.togglePause()
        game.city.step()
        game.present(.library)
        let current = game.city
        game.library = try CityLibrary.local(root: root.appending(path: "Other"), device: "Test")
        await game.save(name: "Harbor", thenOpen: UUID())
        #expect(game.message != nil && game.dialog == .library)
        #expect(game.city == current && game.session.revision == base && game.hasProgress)
        game.changePhase(.inactive)
        let restored = Game(resumeURL: root.appending(path: "Resume.plist"))
        #expect(restored.city.day == current.day && restored.hasProgress)
        #expect(restored.session.revision == base && !restored.city.clock.isPaused)
    }
}

extension InterfaceTests {
    @Test("Building drops accept decreases and increases up to 25 percent", arguments: [130, 101, 100, 99])
    func repriceBuildingDrop(_ startingPrice: Int) throws {
        let game = Game(seed: 17)
        game.city.technology = Technology(level: 10_000)
        let site = try #require(World.positions.first { (try? game.city.preview(.market, at: $0)) != nil })
        let treasury = game.city.treasury
        #expect(try game.city.preview(.market, at: site).cost == 125)

        game.placeAfterDrag(.market, at: site, startingPrice: startingPrice)

        if startingPrice == 99 {
            #expect(game.city.world.building(at: site) == nil)
            #expect(game.city.treasury == treasury)
            #expect(game.dialog == .quoteChanged)
            game.dismiss()
            game.placeAfterDrag(.market, at: site, startingPrice: 125)
        }
        #expect(game.dialog == nil)
        #expect(game.city.world.building(at: site)?.kind == .market)
        #expect(game.city.treasury == treasury - 125)
    }
}

extension InterfaceTests {
    @Test("The food warning counts the residents of homes without food")
    func unfedPopulation() throws {
        let game = Game(seed: 17)
        let home = try #require(game.city.world.buildings.values.first { $0.population > 0 })
        #expect(game.city.world.unfedPopulation == 0)
        game.city.world.buildings[home.origin]?.isFed = false
        #expect(game.city.world.unfedPopulation == home.population)
        let preview = ImageRenderer(content: CityStatus(city: game.city, showsUnhousedWarning: game.showsUnhousedWarning).padding(12).background(.background))
        preview.scale = 3
        Attachment.record(try #require(preview.cgImage), named: "CityStatusWarnings.png")
        game.city.world.buildings[home.origin]?.isFed = true
        #expect(game.city.world.unfedPopulation == 0)
    }
}


extension InterfaceTests {
    @Test("Population warning graphs use saved month ends and separate live counts")
    func populationWarningHistory() throws {
        var city = Simulation(seed: 17, start: .village)
        #expect(PopulationWarning.unhoused.months(in: city).isEmpty)
        #expect(PopulationWarning.unhoused.count(in: city) == 100)
        city.advance(by: .seconds(4))
        #expect(city.history.count == 2)
        let unhoused = PopulationWarning.unhoused.months(in: city)
        let unfed = PopulationWarning.unfed.months(in: city)
        #expect(unhoused.map(\.day) == [99, 199])
        #expect(unhoused.map(\.count) == city.history.map(\.closingPool))
        #expect(unfed.map(\.day) == [99, 199])
        #expect(unfed.map(\.count) == city.history.map { $0.starvingSum / $0.sampleCount })
        #expect(PopulationWarning.unfed.count(in: city) == city.world.unfedPopulation)
    }
}

extension InterfaceTests {
    @Test("City Report axes use compact numbers and span the months actually shown")
    func cityReportAxes() throws {
        let locale = Locale(identifier: "en_US")
        #expect(reportAxisLabel(10_000_000, locale: locale) == "10M")
        #expect(reportAxisLabel(-1_500_000_000, locale: locale) == "-1.5B")
        #expect(reportAxisLabel(9_000, locale: locale) == "9,000")
        #expect(CityReportTrendWindow(historyCount: 0).domain == nil)
        #expect(CityReportTrendWindow(historyCount: 1).domain == -1...1)
        #expect(CityReportTrendWindow(historyCount: 12).domain == 0...11)
        let window = CityReportTrendWindow(historyCount: 3_000)
        #expect(window.months.count == 120)
        #expect(window.domain == 2_880...2_999)

        let history = (0..<3_000).map { index in
            var month = MonthlyStatistics()
            month.closingTreasury = (index % 180) * 100_000
            return month
        }
        let card = TrendCard(metric: .treasury, window: window, history: history, height: 98)
            .frame(width: 235)
            .padding(8)
            .background(.background)
            .environment(\.locale, locale)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 2
        Attachment.record(try #require(renderer.cgImage), named: "LateCityReportTrend.png")
    }

    @Test("The census counts a multi-tile facility once and transport by tile")
    func reportCensus() {
        var world = World()
        world.install(Building(.farm, at: Position(12, 12)))
        world.install(Building(.road, at: Position(11, 12)))
        world.install(Building(.road, at: Position(11, 13)))
        world[Position(30, 30)].terrain = .shanty(origin: Position(30, 30))
        let census = BuildingCensus(world: world)
        #expect(census.byKind == [.farm: 1, .road: 2])
        #expect(census.shanties == 1)
    }

    @Test("Inspector content clears its permanent scrollbar before and after panels expand")
    func inspectorScrollbar() async throws {
        let game = Game(seed: 17)
        game.dashboards = []
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 480),
            styleMask: [.titled], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: Inspector(game: game))
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }

        func find<View: NSView>(_ type: View.Type, in view: NSView) -> View? {
            (view as? View) ?? view.subviews.lazy.compactMap { find(type, in: $0) }.first
        }

        func expectScrollbarGap(in scroll: NSScrollView) throws {
            let content = try #require(find(InspectorScroller.ScrollViewProbe.self, in: scroll))
            let scrollbar = try #require(scroll.verticalScroller)
            let contentEdge = content.convert(content.bounds, to: window.contentView).maxX
            let scrollbarEdge = scrollbar.convert(scrollbar.bounds, to: window.contentView).minX
            #expect(scrollbarEdge - contentEdge >= 5)
        }

        try await Task.sleep(for: .milliseconds(250))
        let scroll = try #require(find(NSScrollView.self, in: host))
        #expect(scroll.scrollerStyle == .legacy)
        #expect(!scroll.autohidesScrollers)
        let width = scroll.contentSize.width
        try expectScrollbarGap(in: scroll)
        game.dashboards = Dashboard.allCases
        try await Task.sleep(for: .milliseconds(250))
        #expect(scroll.contentSize.width == width)
        try expectScrollbarGap(in: scroll)
    }

    @Test("The complete City Report renders with monthly and annual figures")
    func cityReportPreview() throws {
        var city = Simulation(seed: 17, start: .village)
        city.advance(by: .seconds(21))
        #expect(city.history.count == 12)
        let year = try #require(city.lastYear)
        let finances = FinancialBreakdown(year: year)
        #expect(finances.income.count == 4 && finances.expenses.count == 4 && finances.operatingCosts.count == 10)
        #expect(finances.income.compactMap(\.amount).reduce(0, +) == year.revenue)
        #expect(finances.expenses.compactMap(\.amount).reduce(0, +) == year.expenses)
        #expect(finances.operatingCosts.compactMap(\.amount).reduce(0, +) == finances.operatingTotal)
        let report = CityReportContent(city: city, width: 882)
            .padding(.horizontal, 24).padding(.vertical, 10).background(.background)
        let preview = ImageRenderer(content: report)
        preview.scale = 2
        let image = try #require(preview.cgImage)
        #expect(image.height > 1152)
        Attachment.record(image, named: "CityReport.png")
    }
}

extension InterfaceTests {
    @Test("The housing warning turns on above 20 and stays on until zero")
    func housingWarningHysteresis() throws {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let game = Game(seed: 17, resumeURL: url)
        #expect(game.showsUnhousedWarning)
        game.city.populationPool = 0
        #expect(!game.showsUnhousedWarning)
        game.city.populationPool = 20
        #expect(!game.showsUnhousedWarning)
        game.city.populationPool = 21
        #expect(game.showsUnhousedWarning)
        game.city.populationPool = 1
        game.autosave()
        let restored = Game(resumeURL: url)
        #expect(restored.city.populationPool == 1)
        #expect(restored.showsUnhousedWarning)
        restored.city.populationPool = 0
        #expect(!restored.showsUnhousedWarning)
    }

    @Test("Mac status keeps its width as warnings change and the toolbar proposes less space")
    func cityStatusToolbarWidth() throws {
        let game = Game(seed: 17)
        game.city.populationPool = 12_345
        game.city.treasury = 123_456
        func renderStatus(unhoused: Bool) -> ImageRenderer<some View> {
            ImageRenderer(content: CityStatus(city: game.city, showsUnhousedWarning: unhoused)
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 14))
        }
        let quiet = try #require(renderStatus(unhoused: false).cgImage)

        let home = try #require(game.city.world.buildings.values.first { $0.population > 0 })
        game.city.world.buildings[home.origin]?.isFed = false
        game.city.ignite(at: try #require(World.positions.first { game.city.world.cell(at: $0)?.isClear == true }))
        let renderer = renderStatus(unhoused: true)
        let ideal = try #require(renderer.cgImage)
        #expect(quiet.width == ideal.width && quiet.height == ideal.height)

        game.city.populationPool = 1_234_567
        let largerPopulation = renderStatus(unhoused: true)
        let expanded = try #require(largerPopulation.cgImage)
        #expect(expanded.width > ideal.width)
        largerPopulation.proposedSize = ProposedViewSize(width: CGFloat(ideal.width) - 32, height: nil)
        let constrained = try #require(largerPopulation.cgImage)
        #expect(constrained.width == expanded.width)
        #expect(constrained.height == expanded.height)
    }

    @Test("The status date has the same width across months and days within a year")
    func cityStatusDateWidth() throws {
        func width(_ day: Int) throws -> Int {
            let renderer = ImageRenderer(content: CityStatusDate(day: day))
            return try #require(renderer.cgImage).width
        }
        #expect(try width(0) == width(1199))
        #expect(try width(9600) == width(10799))
        #expect(try width(10800) > width(10799))
    }
}

extension InterfaceTests {
    @Test("The atlas indexes all construction tools and groups residences")
    func buildingAtlasCatalog() throws {
        let pages = BuildingAtlasCatalog.categories.flatMap(\.kinds)
        #expect(Set(pages).count == pages.count)
        #expect(pages.filter(\.isResidence) == [.residenceLL])
        #expect(Set(pages + BuildingAtlasCatalog.homes) == Set(BuildingKind.allCases))
        #expect(BuildingAtlasCatalog.homes.compactMap(\.residenceBaseBirthDenominator) == [1300, 100, 225, 1900, 150, 100])
        let deathOdds = BuildingAtlasCatalog.homes.compactMap(\.naturalDeathDenominatorAtCrowdingThreshold)
        #expect(deathOdds == [403, 490, 565, 290, 665, 315])
        let ratings = BuildingAtlasCatalog.homes.compactMap(\.atlasRates)
        #expect(ratings.map { $0.birth } == ["Low", "High", "Moderate", "Low", "High", "High"])
        #expect(ratings.map { $0.death } == ["Moderate", "Moderate", "Low", "High", "Low", "High"])
        for page in pages {
            #expect(!page.operatingNotes.isEmpty)
            #expect(page.operatingNotes.allSatisfy { !$0.isEmpty })
        }

        let tiles = try Tiles.defaultTiles.get()
        for kind in BuildingKind.allCases {
            let site = AtlasSiteLayout(kind: kind)
            #expect(tiles[kind.tile] != nil)
            for example in kind.helpExamples {
                #expect(tiles[example.tile] != nil)
            }
            if kind.isTransport { #expect(tiles[kind.rawValue + "ludr"] != nil) }
            #expect(site.loading.allSatisfy(site.connections.contains))
            if let market = site.market {
                #expect(market.x <= Position.localRangeRadius && market.y <= Position.localRangeRadius)
                #expect(site.connections.count == kind.rules.side * 4)
            }
        }
        #expect(AtlasSiteLayout(kind: .coalPlant).loading == [Position(-1, 1), Position(1, -1)])
        #expect(AtlasSiteLayout(kind: .landfill).connections == [Position(-1, 0), Position(0, -1)])
        #expect(AtlasSiteLayout(kind: .port).water.count == 4)
        #expect(!BuildingKind.landfill.canBeBulldozed)
    }

    @Test("Help has one continuous reading order, complete topics and valid cross-links")
    func helpNavigation() throws {
        let pages = HelpPage.order
        let buildings = BuildingAtlasCatalog.categories.flatMap(\.kinds).map(HelpPage.building)
        #expect(pages.first == .topic(.welcome))
        #expect(pages == HelpTopic.allCases.map(HelpPage.topic) + buildings)
        #expect(Set(pages.map(\.identifier)).count == pages.count)
        for (index, page) in pages.enumerated() {
            #expect(page.neighbor(-1) == (index == 0 ? nil : pages[index - 1]))
            #expect(page.neighbor(1) == (index + 1 == pages.count ? nil : pages[index + 1]))
            #expect(!page.related.isEmpty)
            #expect(!page.related.contains(page))
            #expect(Set(page.related).count == page.related.count)
            #expect(Set(page.related).isSubset(of: Set(pages)))
            if case .topic(let topic) = page {
                #expect(!topic.article.introduction.isEmpty)
                #expect(!topic.article.sections.isEmpty)
            }
        }
        #expect(HelpPage.topic(.welcome).related.contains(.topic(.aboutRebuild)))
        #expect(HelpPage.topic(.aboutRebuild).related.contains(.topic(.licensing)))
        #expect(HelpPage.topic(.welcome).related.contains(.topic(.credits)))
        #expect(HelpPage.topic(.credits).related.contains(.topic(.licensing)))
        #expect(HelpTopic.credits.article.sections.allSatisfy { !$0.text.contains("@") })
        #expect(HelpPage.building(.heavyIndustry).related.contains(.topic(.power)))
        #expect(HelpPage.topic(.freight).related.contains(.building(.coalPlant)))
        #expect(HelpPage.building(.market).related.contains(.topic(.marketTrade)))
        #expect(HelpPage.building(.powerLine).related.contains(.topic(.wires)))
    }

    @Test("Building Atlas renders its housing and freight diagrams")
    func buildingAtlasPreview() throws {
        let tiles = try Tiles.defaultTiles.get()
        for kind in [BuildingKind.residenceLL, .coalPlant, .port] {
            let site = AtlasSite(kind: kind, tiles: tiles)
            let renderer = ImageRenderer(content: site.padding(12).background(.background))
            let image = try #require(renderer.cgImage)
            #expect(image.width > 170 && image.height > 170)
            Attachment.record(image, named: "Atlas-\(kind.rawValue).png")
        }
    }
}

extension InterfaceTests {
    @Test("A91 · Expensive bulldozes quote the exact fee and wait for confirmation")
    func bulldozeConfirmation() throws {
        let game = Game(seed: 17)
        game.city.world = World()
        let school = Position(20, 20)
        let home = Position(30, 30)
        game.city.world.install(Building(.school, at: school))
        game.city.world.install(Building(.residenceLL, at: home))
        let balance = game.city.treasury

        #expect(Demolition(footprint: [school], cost: 1_001).requiresConfirmation)
        #expect(throws: ConstructionError.confirmationRequired) { try game.city.bulldoze(at: school) }
        game.demolish(school)
        #expect(game.dialog == .remove)
        #expect(game.removalFee == 10_000)
        #expect(game.city.treasury == balance)
        game.dismiss()
        #expect(game.city.world.building(at: school)?.kind == .school)
        #expect(game.city.treasury == balance)

        game.demolish(school)
        game.acceptDialog()
        #expect(game.city.world.building(at: school) == nil)
        #expect(game.city.treasury == balance - 10_000)

        #expect(try game.city.previewDemolition(at: home).cost == 1_000)
        game.demolish(home)
        #expect(game.dialog == nil)
        #expect(game.city.world.building(at: home) == nil)
        #expect(game.city.treasury == balance - 11_000)
    }
}

extension InterfaceTests {
    @Test("Inspection activity uses the building's reporting period and rated output")
    func inspectionActivity() throws {
        let site = Position(20, 20)
        var school = Building(.school, at: site)
        school.previousActivity = 23
        let schoolActivity = try #require(InspectionActivity(school))
        #expect(schoolActivity.title == "Activity Last Month")
        #expect(schoolActivity.value == "92%")
        #expect(schoolActivity.fraction == 0.92)
        #expect(school.kind.inspectionInventory.flatMap(\.resources) == [.jobs, .goods])

        var farm = Building(.farm, at: site)
        farm.previousActivity = 600
        let farmActivity = try #require(InspectionActivity(farm))
        #expect(farmActivity.title == "Activity Last Year" && farmActivity.value == "50%")
        farm.previousActivity = Simulation.daysPerYear
        #expect(InspectionActivity(farm)?.value == "100%")
        #expect(farm.kind.inspectionInventory.flatMap(\.resources) == [.jobs])
        #expect(farm.kind.hiresForEachOperation)
        #expect(!school.kind.hiresForEachOperation)

        var mill = Building(.mill, at: site)
        mill.previousActivity = Simulation.daysPerMonth
        #expect(InspectionActivity(mill)?.value == "100%")

        var university = Building(.university, at: site)
        university.previousActivity = 51
        #expect(InspectionActivity(university)?.value == "51%")
        #expect(InspectionActivity(university)?.basis == "Research at full intake")

        var industry = Building(.lightIndustry, at: site)
        industry.previousActivity = 90
        let factoryActivity = try #require(InspectionActivity(industry))
        #expect(factoryActivity.value == "90%" && factoryActivity.fraction == 0.9)
        #expect(factoryActivity.basis == "Max goods with steel and power")
        #expect(InspectionActivity(Building(.track, at: site)) == nil)

        let bar = ImageRenderer(content: InspectionActivityBar(activity: factoryActivity).font(.body))
        let fullWidth = try #require(bar.cgImage)
        bar.proposedSize = ProposedViewSize(width: 110, height: nil)
        let constrained = try #require(bar.cgImage)
        #expect(fullWidth.width > 138)
        #expect(constrained.width == fullWidth.width && constrained.height == fullWidth.height)

        let game = Game(seed: 17)
        game.city.world = World()
        game.city.world.install(school)
        let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
            .padding(14).frame(width: 420).background(.background))
        renderer.scale = 2
        Attachment.record(try #require(renderer.cgImage), named: "SchoolInspection.png")
    }

    @Test("The industry panes hold their height as batch amounts and fuels change")
    func industryBatchInspectionLayout() throws {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()

        func height() throws -> Int {
            let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
                .padding(14).frame(width: 300).background(.background))
            return try #require(renderer.cgImage).height
        }

        game.city.world.install(Building(.lightIndustry, at: site))
        let goodsHeight = try height()
        for batch in GoodsBatch.allCases {
            game.city.world.buildings[site]?.lastGoodsBatch = batch.rawValue
            #expect(try height() == goodsHeight)
        }

        game.city.world = World()
        game.city.world.install(Building(.heavyIndustry, at: site))
        let steelHeight = try height()
        for fuel in SteelBatchFuel.allCases {
            game.city.world.buildings[site]?.lastSteelBatch = SteelBatch(fuel: fuel, steel: fuel.maximumSteel)
            #expect(try height() == steelHeight)
        }
    }

    @Test("Blacksmith steel availability matches what the forge can withdraw")
    func blacksmithSteelAvailability() {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()
        game.city.world.install(Building(.blacksmith, at: site))

        func stockSteel(_ quantity: Int, at point: Position, in kind: BuildingKind) {
            game.city.world.install(Building(kind, at: point))
            game.city.world.buildings[point]?.inventory.steel = quantity
        }

        stockSteel(4, at: Position(11, 20), in: .market)
        stockSteel(1, at: Position(20, 25), in: .market)
        stockSteel(100, at: Position(30, 20), in: .market)
        stockSteel(2, at: Position(19, 20), in: .track)
        stockSteel(100, at: Position(19, 19), in: .track)

        #expect(game.city.blacksmithSteelAvailable(at: site) == 5)
        for remaining in (0..<5).reversed() {
            let withdrawn = game.city.withdraw(.steel, amount: 1, at: site)
            #expect(withdrawn)
            #expect(game.city.blacksmithSteelAvailable(at: site) == remaining)
        }
        let withdrawn = game.city.withdraw(.steel, amount: 1, at: site)
        #expect(!withdrawn)
    }

    @Test("Inspection inventory has a steady height from empty to over capacity",
          arguments: [BuildingKind.market, .track, .lightIndustry, .landfill, .pottery, .blacksmith])
    func inventoryInspectionLayout(kind: BuildingKind) throws {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()
        game.city.world.install(Building(kind, at: site))

        func height(at width: CGFloat, stock: Int) throws -> Int {
            for resource in kind.inspectionInventory.flatMap(\.resources) {
                game.city.world.buildings[site]?.inventory[resource] = stock
            }
            let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
                .padding(14).frame(width: width).background(.background))
            return try #require(renderer.cgImage).height
        }

        for width: CGFloat in [300, 420] {
            let empty = try height(at: width, stock: 0)
            #expect(try height(at: width, stock: 10_000) == empty)
            #expect(try height(at: width, stock: Int(Int32.max)) == empty)
        }
    }

    @Test("Port inspection has a steady height as both trade totals grow")
    func portTradeInspectionLayout() throws {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()
        game.city.world.install(Building(.port, at: site))

        func render(at width: CGFloat, imports: Int, exports: Int) throws -> CGImage {
            for resource in Commodity.portOptions {
                game.city.world.buildings[site]?.trade?.current.imports[resource] = imports
                game.city.world.buildings[site]?.trade?.current.exports[resource] = exports
            }
            let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
                .padding(14).frame(width: width).background(.background))
            return try #require(renderer.cgImage)
        }

        for width: CGFloat in [300, 420] {
            let empty = try render(at: width, imports: 0, exports: 0)
            let busy = try render(at: width, imports: 24_000, exports: 47_000_000)
            let maximum = try render(at: width, imports: Int.max / 2 - 1, exports: Int.max / 2 - 1)
            #expect(busy.height == empty.height && maximum.height == empty.height)
            #expect((empty.dataProvider?.data as Data?) != (busy.dataProvider?.data as Data?))
        }
    }

    @Test("Power inspection keeps its height as grid totals change", arguments: [BuildingKind.substation, .coalPlant])
    func powerInspectionLayout(kind: BuildingKind) throws {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()
        let building = Building(kind, at: site, technology: 500_000)
        game.city.world.install(building)
        game.city.power = PowerNetwork(world: game.city.world)

        func render(at width: CGFloat, generation: Int, delivered: Int, remaining: Int) throws -> CGImage {
            game.city.world.buildings[site]?.generation = generation
            if kind == .substation { game.city.power.delivered[site] = delivered }
            game.city.power.grids[0].remaining = remaining
            let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
                .padding(14).frame(width: width).background(.background))
            return try #require(renderer.cgImage)
        }

        for width: CGFloat in [300, 420] {
            let empty = try render(at: width, generation: 0, delivered: 0, remaining: 0)
            let active = try render(at: width, generation: building.ratedOutput,
                                    delivered: 24_000, remaining: 5_000_000)
            #expect(active.height == empty.height)
            #expect((empty.dataProvider?.data as Data?) != (active.dataProvider?.data as Data?))
        }
    }

    @Test("Housing inspection keeps its height as population crosses the crowding threshold")
    func housingInspectionLayout() throws {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()
        let home = Building(.residenceHH, at: site)
        game.city.world.install(home)
        let threshold = try #require(home.kind.residenceLimit)

        func render(at width: CGFloat, population: Int) throws -> CGImage {
            game.city.world.buildings[site]?.population = population
            let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
                .padding(14).frame(width: width).background(.background))
            return try #require(renderer.cgImage)
        }

        for width: CGFloat in [300, 420] {
            let empty = try render(at: width, population: 0)
            let full = try render(at: width, population: threshold)
            let crowded = try render(at: width, population: Int(Int32.max))
            #expect(full.height == empty.height && crowded.height == empty.height)
            #expect((empty.dataProvider?.data as Data?) != (full.dataProvider?.data as Data?))
        }
    }

    @Test("Pollution, surveyed coal, reserves, and rocket progress stay on one line",
          arguments: [BuildingKind.coalMine, .rocketPad])
    func remainingNumericInspectionLayout(kind: BuildingKind) throws {
        let game = Game(seed: 17)
        let site = Position(20, 20)
        game.city.world = World()
        game.city.world.install(Building(kind, at: site))
        game.city.surveyCoal()

        func render(at width: CGFloat, pollution: Int, coal: Int, reserves: Int, progress: Int) throws -> CGImage {
            game.city.world[site].pollution = pollution
            game.city.world[site].coal = coal
            if kind == .coalMine { game.city.world.buildings[site]?.remainingReserve = reserves }
            game.city.world.buildings[site]?.rocket?.progress = progress
            let renderer = ImageRenderer(content: SiteDetails(game: game, point: site)
                .padding(14).frame(width: width).background(.background))
            return try #require(renderer.cgImage)
        }

        for width: CGFloat in [300, 420] {
            let small = try render(at: width, pollution: 0, coal: 0, reserves: -1, progress: 0)
            let large = try render(at: width, pollution: Int(Int32.max), coal: 199_980,
                                   reserves: 9_000_000, progress: 99)
            #expect(large.height == small.height)
            #expect((small.dataProvider?.data as Data?) != (large.dataProvider?.data as Data?))
        }
    }
}

extension InterfaceTests {
    @Test("A burst of city news pauses once and named saves only replay the log")
    func eventHistory() {
        let game = Game(seed: 17)
        game.speed(.medium)
        game.city.events = [
            .launchResult(day: 0, origin: Position(10, 10), outcome: .failed),
            .fireStarted(day: 0, origin: Position(12, 10))
        ]
        let saved = game.session
        game.collectEvents()
        game.collectEvents()
        #expect(game.announcements.count == 2)
        #expect(game.city.clock.isPaused)
        game.acknowledgeAnnouncements()
        #expect(!game.city.clock.isPaused)
        game.replace(with: saved)
        #expect(game.announcements.isEmpty && !game.city.clock.isPaused)
        #expect(game.log.filter { $0.point != nil }.count == 2)
    }

    @Test("City Report averages market waste from the stored daily observations")
    func wasteTrend() {
        var month = MonthlyStatistics()
        var day = DailyStatistics()
        day.markets.waste = 12
        month.record(day)
        day.markets.waste = 30
        month.record(day)
        #expect(Metric.waste.sample(month) == 21)
    }

    @Test("The Mac report refreshes on a new month and when replacing the city")
    func reportRefresh() {
        let game = Game(seed: 17)
        let initial = game.reportRevision
        game.speed(.medium)
        for _ in 0..<99 { game.city.step() }
        #expect(game.city.history.count == 1)
        #expect(game.reportRevision == initial)
        game.city.step()
        #expect(game.reportRevision == initial + 1)
        game.replace(with: game.session)
        #expect(game.reportRevision == initial + 2)
    }

    @Test("City Report opens as a reusable independent window")
    func cityReportWindow() async throws {
        let menu = try #require(NSApp.mainMenu?.item(withTitle: "City")?.submenu)
        for _ in 0..<2 {
            menu.update()
            let item = try #require(menu.item(withTitle: "City Report"))
            menu.performActionForItem(at: menu.index(of: item))
            for _ in 0..<40 {
                if NSApp.windows.contains(where: { $0.title == "City Report" && $0.isVisible }) { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            let windows = NSApp.windows.filter { $0.title == "City Report" && $0.isVisible }
            #expect(windows.count == 1)
            let window = try #require(windows.first)
            #expect(window.sheetParent == nil && window.styleMask.contains(.resizable))
        }
        NSApp.windows.first { $0.title == "City Report" && $0.isVisible }?.performClose(nil)
    }

    @Test("Help and Building Atlas reuse one independent Mac window")
    func helpWindow() async throws {
        let menu = try #require(NSApp.helpMenu)
        for title in ["LinCity Rebuilt Help", "Building Atlas"] {
            menu.update()
            let item = try #require(menu.item(withTitle: title))
            menu.performActionForItem(at: menu.index(of: item))
            for _ in 0..<40 {
                if NSApp.windows.contains(where: { $0.title == "LinCity Rebuilt Help" && $0.isVisible }) { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            let windows = NSApp.windows.filter { $0.title == "LinCity Rebuilt Help" && $0.isVisible }
            #expect(windows.count == 1)
            let window = try #require(windows.first)
            #expect(window.sheetParent == nil && window.styleMask.contains(.resizable))
            if title == "Building Atlas" { window.performClose(nil) }
        }
    }
}

extension InterfaceTests {
    @Test("Help maps render complete, non-overlapping tile footprints")
    func helpMaps() throws {
        let tiles = try Tiles.defaultTiles.get()
        var seen = Set<String>()
        for map in HelpPage.order.flatMap(\.maps) where seen.insert(map.title).inserted {
            var occupied = Set<Position>()
            for site in map.placements {
                let tile = try #require(tiles[site.tile])
                let cells = Position(site.x, site.y).square(side: tile.image.width / 16)
                #expect(occupied.isDisjoint(with: cells), "\(map.title) overlaps at \(site.tile)")
                occupied.formUnion(cells)
            }
            let image = try #require(map.image(using: tiles))
            Attachment.record(image, named: map.title + ".png")
        }
        #expect(seen.count == 17)
    }
}

extension InterfaceTests {
    @Test("Dashboard market totals include waste and numeric updates preserve panel size")
    func dashboards() throws {
        let game = Game(seed: 17)
        let market = try #require(game.city.world.markets.first)
        let before = ResourceReading.readings(game.city)
        #expect(before.count == 10 && before.allSatisfy { $0.change == nil })
        func render(_ panel: Dashboard) throws -> CGImage {
            try #require(ImageRenderer(content: DashboardContents(panel: panel, city: game.city)
                .frame(width: 225).padding(10).background(.background)).cgImage)
        }
        let sizes = try Dashboard.allCases.map(render)
        game.city.world.buildings[market]?.inventory.waste += 123
        let rows = ResourceReading.readings(game.city)
        #expect(rows.first { $0.id == "Waste" }?.current == (before.first { $0.id == "Waste" }?.current ?? 0) + 123)
        game.speed(.medium)
        for _ in 0..<99 { game.city.step() }
        let closed = ResourceReading.readings(game.city)
        #expect(closed.allSatisfy { $0.reference == $0.current && $0.change == 0 })
        game.city.world.buildings[market]?.inventory.waste += 10
        #expect(ResourceReading.readings(game.city).first { $0.id == "Waste" }?.change ?? 0 > 0)
        game.city.treasury = -1_234_567_890
        game.city.closeYear()
        game.city.populationPool = 1_234_567
        for (panel, small) in zip(Dashboard.allCases, sizes) {
            let large = try render(panel)
            #expect(small.width == large.width && small.height == large.height)
            Attachment.record(large, named: panel.rawValue + ".png")
        }
        #expect(ResourceReading(id: "Test", current: 0, reference: 5).change == -1)
        #expect(ResourceReading(id: "Test", current: 5, reference: 0).change == 1)
    }
}
