import SwiftUI

extension Layer {
    var keyboardKey: KeyEquivalent {
        switch self {
        case .normal: "."
        case .pollution: "l"
        case .jobs: "u"
        case .hunger: "s"
        case .housing: "h"
        case .power: "e"
        case .fire: "f"
        case .health: "d"
        case .cricket: "c"
        case .coal: "o"
        case .transitCapacity: "t"
        }
    }
}

enum MapNavigationKey: CaseIterable {
    case left, right, up, down, home

    var title: String {
        switch self {
        case .left: "Pan left"
        case .right: "Pan right"
        case .up: "Pan up"
        case .down: "Pan down"
        case .home: "Fit City"
        }
    }

    func apply(to camera: inout Camera) {
        let distance: CGFloat = 64
        switch self {
        case .left: camera.move(x: distance, y: 0)
        case .right: camera.move(x: -distance, y: 0)
        case .up: camera.move(x: 0, y: distance)
        case .down: camera.move(x: 0, y: -distance)
        case .home: camera.zoom(0)
        }
    }
}

extension Game {
    var acceptsMapKeys: Bool {
        !showsGuidedTour && dialog == nil && announcements.isEmpty
    }

    func handleMapCharacter(_ key: Character) -> Bool {
        guard acceptsMapKeys else { return false }
        if let layer = Layer.allCases.first(where: { $0.keyboardKey.character == key }) {
            selectMapOverlay(layer)
            return true
        }
        switch key {
        case "i": choose(.inspect)
        case "b": choose(.demolish)
        case " " where city.routePreview == nil: togglePause()
        default: return false
        }
        return true
    }

    func selectMapOverlay(_ layer: Layer) {
        if canShow(layer) {
            show(layer)
        } else {
            note("Survey coal deposits before viewing the Coal overlay.")
        }
    }
}
