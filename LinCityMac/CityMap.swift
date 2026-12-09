import CitySimulation
import SwiftUI

struct CityMap: NSViewRepresentable {
    let game: Game
    let dropArea: MapDropArea
    func makeNSView(context: Context) -> MapView {
        let view = MapView(game: game)
        dropArea.mapView = view
        return view
    }
    func updateNSView(_ view: MapView, context: Context) {
        // Register the inputs read by AppKit's deferred draw pass.
        _ = (game.session, game.camera, game.previewTool, game.inspection?.point, game.previewPosition, game.demolitionPreview, game.layer, game.tileSetChoice)
        _ = game.transitResource
        dropArea.mapView = view
        view.dropArea = dropArea
        view.requestRedraw()
    }
}

final class MapView: MapSurface {
    var dropArea = MapDropArea()
    private var pickedUpOnMouseDown = false
    private var draggedCopy = false
    private var inspectionTimer: Task<Void, Never>?
    private var didInspect = false
    private var down: CGPoint?
    private var start: Position?
    private var quote: Placement?
    private var panning = false
    private var tracking: NSTrackingArea?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(game: Game) {
        super.init(game: game, overview: false)
        setAccessibilityLabel("City map")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = self
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        Task { @MainActor [weak self] in
            guard let self, bounds.size != game.camera.size else { return }
            game.camera.size = bounds.size
            game.camera.constrain()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self)
        addTrackingArea(area)
        tracking = area
    }

    private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    private var copyDropArea: MapDropArea {
        guard dropArea.map.isEmpty else { return dropArea }
        let fallback = MapDropArea(map: bounds)
        fallback.mapView = self
        return fallback
    }

    private func globalPoint(_ local: CGPoint) -> CGPoint {
        let frame = copyDropArea.map
        return CGPoint(x: frame.minX + local.x, y: frame.minY + local.y)
    }

    override func mouseMoved(with event: NSEvent) {
        let location = point(event)
        if let drag = game.drag {
            game.dragBuilding(drag.kind, to: globalPoint(location), in: copyDropArea)
        } else {
            game.hover = game.camera.position(location)
        }
    }

    override func mouseExited(with event: NSEvent) {
        game.hover = nil
        if let drag = game.drag {
            let location = globalPoint(point(event))
            if copyDropArea.containsWindowPoint(location) {
                game.dragBuilding(drag.kind, to: location, in: MapDropArea())
            } else {
                game.endDragOutsideWindow()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        resetPointer()
        window?.makeFirstResponder(self)
        let location = point(event)
        if event.modifierFlags.contains(.option) {
            guard game.dialog == nil, let p = game.camera.position(location) else { return }
            let kind = game.city.world.building(at: p)?.kind
                ?? (game.city.world.cell(at: p)?.terrain == .water ? .water : nil)
            guard let kind, game.city.availableTools.contains(kind) else { return }
            game.choose(.inspect)
            game.dragCancelled = false
            down = location
            pickedUpOnMouseDown = true
            game.dragBuilding(kind, to: globalPoint(location), in: copyDropArea)
            return
        }
        if game.drag != nil {
            down = location
            return
        }
        guard let p = game.camera.position(location) else { return }
        down = location
        start = p
        game.hover = p
        panning = false
        if game.tool == .inspect {
            inspectionTimer = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                guard let self, self.game.active, self.game.tool == .inspect,
                    self.game.dialog == nil else { return }
                self.game.beginInspection(at: p, anchor: location)
                self.didInspect = true
            }
        } else if case .build(let kind) = game.tool {
            if kind.supportsDragRoute { game.plan([p]) } else { quote = try? game.city.preview(kind, at: p) }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down, !didInspect else { return }
        let location = point(event)
        let dx = location.x - down.x
        let dy = location.y - down.y
        if let drag = game.drag {
            if hypot(dx, dy) > 4 { draggedCopy = true }
            game.dragBuilding(drag.kind, to: globalPoint(location), in: copyDropArea)
            return
        }
        guard let start else { return }
        if case .build(let kind) = game.tool, kind.supportsDragRoute {
            if let p = game.camera.position(location) {
                game.plan(from: start, to: p)
            }
        } else if game.tool == .demolish {
            if bounds.contains(location), let p = game.camera.position(location) {
                game.previewDemolition(from: start, through: p)
            } else {
                game.clearDemolitionPreview()
            }
        } else if panning || hypot(dx, dy) > 4 {
            inspectionTimer?.cancel()
            panning = true
            game.hover = nil
            self.down = location
            game.camera.move(x: dx, y: dy)
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer { resetPointer() }
        if let drag = game.drag, down != nil {
            if !pickedUpOnMouseDown || draggedCopy {
                game.dropBuilding(drag.kind, at: globalPoint(point(event)), in: copyDropArea)
            }
            return
        }
        guard let start, !panning, !didInspect else { return }
        let end = game.camera.position(point(event))
        if case .build(let kind) = game.tool, kind.supportsDragRoute {
            if !kind.isTransport, let end { game.plan(from: start, to: end) }
            if !game.inspectAfterRoute, end != nil, game.city.routePreview?.obstruction == nil { game.confirm() }
            return
        }
        if game.tool == .demolish {
            if bounds.contains(point(event)), let end { game.demolish(start, through: end) }
            return
        }
        guard start == end else { return }
        switch game.tool {
        case .inspect: game.openSiteAction(at: start)
        case .demolish: break
        case .build(let kind):
            if let quote, quote.kind == kind {
                game.placeAfterDrag(kind, at: start, startingPrice: quote.cost)
            } else {
                do { _ = try game.city.preview(kind, at: start) } catch { game.note(error.reason) }
            }
        }
    }

    private func resetPointer() {
        game.clearDemolitionPreview()
        inspectionTimer?.cancel()
        inspectionTimer = nil
        game.inspection = nil
        didInspect = false
        pickedUpOnMouseDown = false
        draggedCopy = false
        down = nil
        start = nil
        quote = nil
        panning = false
    }

    private func navigate() {
        if start != nil { game.cancelRoute() }
        resetPointer()
        game.hover = nil
    }

    override func keyDown(with event: NSEvent) {
        guard game.acceptsMapKeys,
            event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
            let character = event.charactersIgnoringModifiers?.first
        else { return super.keyDown(with: event) }

        let navigation: MapNavigationKey
        switch character.utf16.first.map(Int.init) {
        case NSLeftArrowFunctionKey: navigation = .left
        case NSRightArrowFunctionKey: navigation = .right
        case NSUpArrowFunctionKey: navigation = .up
        case NSDownArrowFunctionKey: navigation = .down
        case NSHomeFunctionKey: navigation = .home
        default:
            if !game.handleMapCharacter(character) { super.keyDown(with: event) }
            return
        }
        navigate()
        navigation.apply(to: &game.camera)
    }

    override func scrollWheel(with event: NSEvent) {
        navigate()
        let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
        game.camera.move(x: event.scrollingDeltaX * multiplier, y: event.scrollingDeltaY * multiplier)
    }

    override func magnify(with event: NSEvent) {
        navigate()
        game.camera.zoom(1 + event.magnification, at: point(event))
    }

    override func cancelOperation(_ sender: Any?) {
        resetPointer()
        game.choose(.inspect)
    }
}
