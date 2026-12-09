import SwiftUI
import Testing

@testable import CitySimulation
@testable import LinCity

@MainActor struct DragTests {
    @Test("Dragging from the picker builds once, and clicking selects the tool")
    func picker() async throws {
        let game = Game(seed: 17)
        let host = NSHostingView(rootView: GameWindow(game: game))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1320, height: 810),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(400))
        let origin = try #require(
            World.positions.first { p in
                (20...75).contains(p.x) && (20...75).contains(p.y)
                    && (try? game.city.preview(.farm, at: p)) != nil
            })
        game.camera.center(on: origin)
        let target = CGPoint(x: 233 + game.camera.size.width / 2, y: game.camera.size.height / 2)
        let row = CGPoint(x: 55, y: 133)
        func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
            try #require(
                NSEvent.mouseEvent(
                    with: type,
                    location: host.convert(point, to: nil), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        func send(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
            window.sendEvent(try event(type, point))
            try await Task.sleep(for: .milliseconds(50))
        }
        game.choose(.build(.market))
        let before = game.city
        try await send(.leftMouseDown, row)
        try await send(.leftMouseDragged, target)
        #expect(game.previewPosition == origin && game.drag?.kind == .farm)
        try await send(.leftMouseDragged, CGPoint(x: host.bounds.maxX + 30, y: target.y))
        #expect(game.drag == nil && game.tool == .inspect)
        try await send(.leftMouseDragged, target)
        #expect(game.drag == nil)
        try await send(.leftMouseUp, target)
        #expect(game.city == before && game.tool == .inspect)

        try await send(.leftMouseDown, row)
        try await send(.leftMouseDragged, CGPoint(x: 90, y: row.y))
        try await send(.leftMouseDragged, target)
        #expect(game.drag?.kind == .farm)
        #expect(game.drag?.origin == origin)
        try await send(.leftMouseUp, target)
        #expect(game.drag == nil)
        #expect(game.tool == .inspect)
        #expect(game.city.world.buildings[origin]?.kind == .farm)
        let built = game.city
        game.choose(.build(.market))
        try await send(.leftMouseDown, row)
        try await send(.leftMouseDragged, target)
        try await send(.leftMouseUp, target)
        #expect(game.city == built && game.drag == nil && game.tool == .inspect)
        try await send(.leftMouseDown, row)
        try await send(.leftMouseUp, row)
        #expect(game.tool == .build(.farm))
        let map = try #require(host.hitTest(host.convert(target, to: host.superview)) as? MapView)
        for _ in 0..<2 {
            let site = try #require(
                World.positions.first { p in
                    (20...75).contains(p.x) && (20...75).contains(p.y)
                        && (try? game.city.preview(.farm, at: p)) != nil
                })
            game.camera.center(on: site)
            map.mouseMoved(with: try event(.mouseMoved, target))
            #expect(game.previewPosition == site)
            map.mouseDown(with: try event(.leftMouseDown, target))
            map.mouseUp(with: try event(.leftMouseUp, target))
            #expect(game.city.world.buildings[site]?.kind == .farm)
            #expect(game.tool == .build(.farm))
        }
    }
}

extension DragTests {
    @Test("Cancelled drags and drops over controls do not build or charge the player")
    func cancellation() throws {
        let game = Game(seed: 17)
        let origin = try #require(World.positions.first { (try? game.city.preview(.market, at: $0)) != nil })
        game.camera.size = CGSize(width: 300, height: 300)
        game.camera.center = CGPoint(x: CGFloat(origin.x) + 0.5, y: CGFloat(origin.y) + 0.5)
        let before = game.city
        let area = MapDropArea(
            map: CGRect(x: 230, y: 0, width: 300, height: 300),
            controls: CGRect(x: 240, y: 10, width: 280, height: 60),
            playback: CGRect(x: 270, y: 230, width: 220, height: 60))
        let target = CGPoint(x: 380, y: 150)
        for point in [CGPoint(x: 90, y: 100), CGPoint(x: 380, y: 40), CGPoint(x: 380, y: 250)] {
            game.choose(.build(.farm))
            game.dragBuilding(.market, to: target, in: area)
            #expect(game.previewTool == .build(.market) && game.previewPosition == origin)
            game.dropBuilding(.market, at: point, in: area)
            #expect(game.city == before && game.tool == .inspect)
        }
        game.dragBuilding(.market, to: target, in: area)
        game.choose(.inspect)
        game.dragBuilding(.market, to: target, in: area)
        game.dropBuilding(.market, at: target, in: area)
        #expect(game.drag == nil && game.city == before && game.tool == .inspect)
    }
}

extension DragTests {
    @Test("Sidebar drops retain the starting price across drag updates")
    func priceChangeDuringPickerDrag() throws {
        let game = Game(seed: 17)
        let origin = try #require(World.positions.first { (try? game.city.preview(.market, at: $0)) != nil })
        let area = MapDropArea(map: CGRect(x: 230, y: 0, width: 300, height: 300))
        let target = CGPoint(x: 380, y: 150)
        game.camera.size = area.map.size
        game.camera.center = CGPoint(x: CGFloat(origin.x) + 0.5, y: CGFloat(origin.y) + 0.5)

        game.dragBuilding(.market, to: CGPoint(x: 90, y: 150), in: area)
        game.city.technology = Technology(level: 12_000)
        game.dragBuilding(.market, to: target, in: area)
        game.dropBuilding(.market, at: target, in: area)

        #expect(game.dialog == .quoteChanged)
        #expect(game.city.treasury == 0)
        #expect(game.city.world.building(at: origin) == nil)
        #expect(game.drag == nil)

        game.dismiss()
        game.dragBuilding(.market, to: target, in: area)
        game.dropBuilding(.market, at: target, in: area)
        #expect(game.city.world.building(at: origin)?.kind == .market)
        #expect(game.city.treasury == -130)
    }
}

extension DragTests {
    @Test("Sidebar transport drops wait for confirmation and return to Inspect",
          arguments: [BuildingKind.track, .road, .rail])
    func sidebarRoute(_ kind: BuildingKind) throws {
        let game = Game(seed: 17)
        game.city.technology = Technology(level: 200_000)
        let origin = try #require(World.positions.first { (try? game.city.preview(kind, at: $0)) != nil
            && game.city.world.building(at: $0) == nil })
        let area = MapDropArea(map: CGRect(x: 230, y: 0, width: 300, height: 300))
        let target = CGPoint(x: 380, y: 150)
        game.camera.size = area.map.size
        game.camera.center = CGPoint(x: CGFloat(origin.x) + 0.5, y: CGFloat(origin.y) + 0.5)
        let treasury = game.city.treasury

        for confirm in [false, true] {
            game.dragBuilding(kind, to: target, in: area)
            game.dropBuilding(kind, at: target, in: area)
            let route = try #require(game.city.routePreview)
            #expect(game.tool == .build(kind))
            #expect(route.requested == [origin] && route.canConfirm)
            #expect(game.city.treasury == treasury)
            #expect(game.city.world.building(at: origin) == nil)

            if confirm { game.confirm() } else { game.cancelRoute() }
            #expect(game.tool == .inspect && game.city.routePreview == nil)
            #expect(game.city.treasury == treasury - (confirm ? route.cost : 0))
            #expect(game.city.world.building(at: origin)?.kind == (confirm ? kind : nil))
        }
    }
}

extension DragTests {
    @Test("Option-click and Option-drag copy a building using sidebar drop rules")
    func copyFromMap() throws {
        let game = Game(seed: 17)
        let frame = CGRect(x: 0, y: 0, width: 750, height: 600)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let map = MapView(game: game)
        window.contentView = map
        game.camera.size = frame.size
        let market = try #require(game.city.world.markets.first)
        let source = Position(market.x + 1, market.y + 1)
        func location(_ site: Position) -> CGPoint {
            let rect = game.camera.rect(site)
            return CGPoint(x: rect.midX, y: rect.midY)
        }
        func openSite() throws -> Position {
            try #require(World.positions.first {
                map.bounds.contains(location($0)) && (try? game.city.preview(.market, at: $0)) != nil
            })
        }
        func event(_ type: NSEvent.EventType, at point: CGPoint, option: Bool = false) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: map.convert(point, to: nil), modifierFlags: option ? .option : [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                clickCount: 1, pressure: 1))
        }
        func event(_ type: NSEvent.EventType, _ site: Position, option: Bool = false) throws -> NSEvent {
            try event(type, at: location(site), option: option)
        }

        let treasury = game.city.treasury
        let target = try openSite()
        map.mouseDown(with: try event(.leftMouseDown, source, option: true))
        map.mouseDragged(with: try event(.leftMouseDragged, target, option: true))
        map.mouseDragged(with: try event(.leftMouseDragged, at: CGPoint(x: -20, y: 200), option: true))
        #expect(game.drag == nil && game.tool == .inspect)
        map.mouseDragged(with: try event(.leftMouseDragged, target, option: true))
        map.mouseUp(with: try event(.leftMouseUp, target, option: true))
        #expect(game.drag == nil && game.city.treasury == treasury)

        map.mouseDown(with: try event(.leftMouseDown, source, option: true))
        map.mouseUp(with: try event(.leftMouseUp, source, option: true))
        #expect(game.drag?.kind == .market)
        #expect(game.city.treasury == treasury)
        let first = try openSite()
        map.mouseMoved(with: try event(.mouseMoved, first))
        #expect(game.previewPosition == first)
        map.mouseDown(with: try event(.leftMouseDown, first))
        map.mouseUp(with: try event(.leftMouseUp, first))
        #expect(game.city.world.building(at: first)?.kind == .market)
        #expect(game.drag == nil && game.tool == .inspect)

        let second = try openSite()
        map.mouseDown(with: try event(.leftMouseDown, source, option: true))
        map.mouseDragged(with: try event(.leftMouseDragged, second, option: true))
        map.mouseUp(with: try event(.leftMouseUp, second, option: true))
        #expect(game.city.world.building(at: second)?.kind == .market)
        #expect(game.city.world.building(at: source)?.origin == market)
        #expect(game.city.treasury == treasury - 200)
        #expect(game.drag == nil && game.tool == .inspect)

        map.mouseDown(with: try event(.leftMouseDown, source, option: true))
        map.mouseUp(with: try event(.leftMouseUp, source, option: true))
        map.cancelOperation(nil)
        #expect(game.drag == nil && game.city.treasury == treasury - 200)
    }
}

extension DragTests {
    @Test("Dragging the Mac bulldozer highlights and removes only matching sites")
    func bulldozeDrag() throws {
        let game = Game(seed: 17)
        game.city.world = World()
        let start = Position(20, 20)
        let end = Position(21, 21)
        let road = Position(21, 20)
        game.city.world.install(Building(.track, at: start))
        game.city.world.install(Building(.track, at: end))
        game.city.world.install(Building(.road, at: road))
        let frame = CGRect(x: 0, y: 0, width: 480, height: 360)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let map = MapView(game: game)
        window.contentView = map
        game.camera.size = frame.size
        game.camera.center(on: start)
        game.choose(.demolish)
        let balance = game.city.treasury

        func event(_ type: NSEvent.EventType, _ position: Position) throws -> NSEvent {
            let rect = game.camera.rect(position)
            let local = CGPoint(x: rect.midX, y: rect.midY)
            return try #require(NSEvent.mouseEvent(
                with: type, location: map.convert(local, to: nil), modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                clickCount: 1, pressure: 1))
        }

        map.mouseDown(with: try event(.leftMouseDown, start))
        map.mouseDragged(with: try event(.leftMouseDragged, end))
        #expect(game.demolitionPreview?.sites.count == 2)
        #expect(game.city.treasury == balance)
        map.mouseUp(with: try event(.leftMouseUp, end))
        #expect(game.demolitionPreview == nil)
        #expect(game.dialog == .remove && game.removalCount == 2 && game.removalFee == 20)
        #expect(game.city.world.building(at: start)?.kind == .track)
        #expect(game.city.treasury == balance)
        game.dismiss()
        #expect(game.city.world.building(at: end)?.kind == .track)
        map.mouseDown(with: try event(.leftMouseDown, start))
        map.mouseDragged(with: try event(.leftMouseDragged, end))
        map.mouseUp(with: try event(.leftMouseUp, end))
        game.acceptDialog()
        #expect(game.city.world.building(at: start) == nil)
        #expect(game.city.world.building(at: end) == nil)
        #expect(game.city.world.building(at: road)?.kind == .road)
        #expect(game.city.treasury == balance - 20)
    }
}
