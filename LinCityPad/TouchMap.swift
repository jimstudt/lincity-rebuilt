import CitySimulation
import SwiftUI
import UIKit

struct TouchMap: UIViewRepresentable {
    let game: Game
    let placement: PadPlacement
    func makeUIView(context: Context) -> TouchSurface { TouchSurface(game: game, placement: placement) }
    func updateUIView(_ view: TouchSurface, context: Context) {
        _ = (game.session, game.camera, game.layer, game.inspection?.point, game.tool, game.hover, game.demolitionPreview, game.tileSetChoice)
        _ = game.transitResource
        view.updateKeyboardFocus(enabled: game.acceptsMapKeys)
        view.setNeedsDisplay()
    }
}

final class TouchSurface: MapSurface, UIGestureRecognizerDelegate {
    private let placement: PadPlacement
    private var start: CGPoint?
    private var previous: CGPoint?
    private var pinch: Camera.Pinch?
    private var dragTool: Tool?
    private var trackpadPinch: Camera.Pinch?
    private var keyboardEnabled = false

    init(game: Game, placement: PadPlacement) {
        self.placement = placement
        super.init(game: game, overview: false)
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityLabel = "City map"
        accessibilityIdentifier = "cityMap"
        let trackpad = UIPinchGestureRecognizer(target: self, action: #selector(magnify))
        trackpad.delegate = self
        addGestureRecognizer(trackpad)
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrollMap))
        scroll.allowedScrollTypesMask = .continuous
        scroll.delegate = self
        addGestureRecognizer(scroll)
        let single = UITapGestureRecognizer(target: self, action: #selector(tap))
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTap))
        double.numberOfTapsRequired = 2
        // A held inspection must never become a site action on release.
        let hold = UILongPressGestureRecognizer(target: nil, action: nil)
        hold.minimumPressDuration = 0.35
        hold.cancelsTouchesInView = false
        addGestureRecognizer(hold)
        single.require(toFail: hold)
        single.require(toFail: double)
        for tap in [single, double] {
            tap.cancelsTouchesInView = false
            addGestureRecognizer(tap)
        }
    }

    override var canBecomeFirstResponder: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateKeyboardFocus(enabled: game.acceptsMapKeys)
    }

    func updateKeyboardFocus(enabled: Bool) {
        let shouldRespond = enabled && window != nil
        guard keyboardEnabled != shouldRespond else { return }
        keyboardEnabled = shouldRespond
        if shouldRespond {
            DispatchQueue.main.async { [weak self] in
                guard let self, keyboardEnabled, window != nil else { return }
                becomeFirstResponder()
            }
        } else if isFirstResponder {
            resignFirstResponder()
        }
    }

    override var keyCommands: [UIKeyCommand]? {
        guard game.acceptsMapKeys else { return nil }
        let overlays = Layer.allCases.map { keyboardCommand(String($0.keyboardKey.character), title: $0.rawValue) }
        let navigation = MapNavigationKey.allCases.map { keyboardCommand($0.iPadInput, title: $0.title) }
        return overlays + navigation + [
            keyboardCommand("i", title: "Inspect"),
            keyboardCommand("b", title: "Bulldoze"),
            keyboardCommand(" ", title: "Play or pause"),
            keyboardCommand("0", title: "Fit City")
        ]
    }

    private func keyboardCommand(_ input: String, title: String) -> UIKeyCommand {
        let command = UIKeyCommand(input: input, modifierFlags: [], action: #selector(handleMapKey(_:)))
        command.discoverabilityTitle = title
        command.wantsPriorityOverSystemBehavior = true
        command.allowsAutomaticMirroring = false
        return command
    }

    @objc private func handleMapKey(_ command: UIKeyCommand) {
        guard game.acceptsMapKeys, let input = command.input else { return }
        let navigation = input == "0" ? .home : MapNavigationKey.allCases.first(where: { $0.iPadInput == input })
        if let navigation {
            navigate(using: navigation)
        } else if let key = input.first {
            _ = game.handleMapCharacter(key)
        }
    }

    private func navigate(using navigation: MapNavigationKey) {
        reset()
        placement.cancel(game)
        game.clearPreview()
        navigation.apply(to: &game.camera)
    }

    // Trackpad gestures arrive without touch points. Direct touches still use
    // the same pair of fingers for both translation and magnification.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive event: UIEvent) -> Bool {
        if gestureRecognizer is UIPanGestureRecognizer { return event.type == .scroll }
        return event.type == .transform
    }

    @objc private func scrollMap(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            reset()
            placement.cancel(game)
            game.clearPreview()
        case .changed, .ended:
            break
        default:
            return
        }
        game.camera.pan(by: gesture.translation(in: self))
        gesture.setTranslation(.zero, in: self)
        setNeedsDisplay()
    }

    @objc private func magnify(_ gesture: UIPinchGestureRecognizer) {
        let point = gesture.location(in: self)
        switch gesture.state {
        case .began:
            reset()
            placement.cancel(game)
            game.clearPreview()
            trackpadPinch = Camera.Pinch(camera: game.camera, at: point)
        case .changed, .ended:
            break
        default:
            trackpadPinch = nil
            return
        }
        trackpadPinch?.update(&game.camera, magnification: gesture.scale, at: point)
        if gesture.state == .ended { trackpadPinch = nil }
        setNeedsDisplay()
    }

    override var accessibilityValue: String? {
        get {
            let camera = game.camera
            let percent = Int((100 * camera.cellSize / Camera.normalScale).rounded())
            return "Center \(camera.focus.x), \(camera.focus.y), zoom \(percent)%"
        }
        set { super.accessibilityValue = newValue }
    }

    @objc private func tap(_ gesture: UITapGestureRecognizer) {
        guard let site = game.camera.position(gesture.location(in: self)) else { return }
        switch game.tool {
        case .inspect: game.openSiteAction(at: site)
        case .demolish: game.hover = site
        case .build: break
        }
    }

    @objc private func doubleTap(_ gesture: UITapGestureRecognizer) {
        game.clearPreview()
        game.camera.resetZoom(at: gesture.location(in: self))
    }

    private func contacts(_ event: UIEvent?) -> [CGPoint] {
        (event?.touches(for: self) ?? []).compactMap {
            $0.phase == .ended || $0.phase == .cancelled ? nil : $0.location(in: self)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let points = contacts(event)
        if points.count == 1 {
            start = points.first
            previous = start
            if let start, let site = game.camera.position(start) {
                game.beginInspection(at: site, anchor: start)
            }
        } else {
            reset()
            placement.cancel(game)
            game.clearPreview()
            if points.count == 2 {
                pinch = Camera.Pinch(camera: game.camera, first: points[0], second: points[1])
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let points = contacts(event)
        if let pinch, points.count == 2 {
            pinch.update(&game.camera, first: points[0], second: points[1])
            setNeedsDisplay()
            return
        }
        guard let start, let previous, points.count == 1, let point = points.first else { return }
        if dragTool == nil {
            guard hypot(point.x - start.x, point.y - start.y) >= 10 else { return }
            game.inspection = nil
            dragTool = game.tool
        }
        guard game.tool == dragTool else { return }
        if case .build = game.tool, cancelBuildAtEdge(point) { return }
        switch game.tool {
        case .inspect:
            game.camera.pan(by: CGPoint(x: point.x - previous.x, y: point.y - previous.y))
        case .build(let kind) where kind.supportsDragRoute:
            if let first = game.camera.position(start), let last = game.camera.position(point) {
                game.plan(from: first, to: last)
            }
        case .build(let kind):
            placement.move(kind, to: convert(point, to: nil), game: game)
        case .demolish:
            if bounds.contains(point), let first = game.camera.position(start), let last = game.camera.position(point) {
                game.previewDemolition(from: first, through: last)
            } else {
                game.clearDemolitionPreview()
            }
        }
        self.previous = point
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { reset() }
        guard let touch = touches.first, game.tool == dragTool else { return }
        if case .build = dragTool, cancelBuildAtEdge(touch.location(in: self)) { return }
        switch dragTool {
        case .demolish:
            let point = touch.location(in: self)
            if bounds.contains(point), let start, let first = game.camera.position(start),
                let last = game.camera.position(point)
            {
                if first == last { game.hover = first }
                else { game.demolish(first, through: last) }
            }
        case .build(let kind) where kind.supportsDragRoute && !kind.isTransport:
            let point = touch.location(in: self)
            if bounds.contains(point), let start, let first = game.camera.position(start),
               let last = game.camera.position(point) {
                game.plan(from: first, to: last)
            }
        case .build(let kind) where !kind.supportsDragRoute:
            placement.finish(kind, at: touch.location(in: nil), game: game)
        default:
            break
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        reset()
        placement.cancel(game)
        game.clearPreview()
    }

    private func cancelBuildAtEdge(_ point: CGPoint) -> Bool {
        guard placement.isAtScreenEdge(convert(point, to: nil)) else { return false }
        reset()
        placement.cancel(game)
        game.clearPreview()
        setNeedsDisplay()
        return true
    }

    private func reset() {
        game.clearDemolitionPreview()
        game.inspection = nil
        start = nil
        previous = nil
        pinch = nil
        dragTool = nil
    }
}

private extension MapNavigationKey {
    var iPadInput: String {
        switch self {
        case .left: UIKeyCommand.inputLeftArrow
        case .right: UIKeyCommand.inputRightArrow
        case .up: UIKeyCommand.inputUpArrow
        case .down: UIKeyCommand.inputDownArrow
        case .home: UIKeyCommand.inputHome
        }
    }
}

extension Game {
    func clearPreview() {
        if city.routePreview != nil { cancelRoute() }
        clearDemolitionPreview()
        hover = nil
    }
}
