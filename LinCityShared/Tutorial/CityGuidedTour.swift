import SwiftUI

enum CityTourTarget: String {
    case construction, inspect, bulldoze, information, playback, help

    private func note(_ prose: LocalizedStringKey) -> TutorialNote {
        TutorialNote(prose: prose, target: rawValue)
    }

    static let notes: [TutorialNote] = {
        #if os(iOS)
        [
            Self.construction.note("Tap a category, then tap a building to select it for repeated placement. Drag a building out onto the map to place it once."),
            Self.inspect.note("Tap Inspect, then touch and hold a square to see what’s there."),
            Self.bulldoze.note("Tap Bulldoze to clear a site. Drag across matching sites to clear a line or area."),
            Self.information.note("Layers color the map, Panels show live figures, City Report shows trends, and the event log keeps your messages."),
            Self.playback.note("Choose a speed with the multiplier. Use play and pause to start or stop time."),
            Self.help.note("Tap the question mark for Help and the Building Atlas.")
        ]
        #else
        [
            Self.construction.note("The Farm is one of your construction tools. Click a tool to place it repeatedly, or drag it onto the map to place it once."),
            Self.inspect.note("Choose Inspect and click and hold on a square to see what’s there."),
            Self.bulldoze.note("Choose Bulldoze to clear a site. Drag across matching sites to clear a line or area."),
            Self.help.note("Click the question mark to open Help and the Building Atlas in their own window.")
        ]
        #endif
    }()
}

extension View {
    func cityTourTarget(_ target: CityTourTarget?) -> some View {
        tutorialTarget(target?.rawValue)
    }

    func cityGuidedTour(game: Game, windowTargets: [String: CGRect] = [:],
                        onTargetChange: @escaping (String?) -> Void = { _ in }) -> some View {
        disabled(game.showsGuidedTour)
            .allowsHitTesting(!game.showsGuidedTour)
            .accessibilityHidden(game.showsGuidedTour)
            .overlayPreferenceValue(TutorialTargetBounds.self) { targets in
                if game.showsGuidedTour {
                    TutorialOverlay(notes: CityTourTarget.notes, targets: targets,
                                    windowTargets: windowTargets, targetsWithSeparateHighlight: Set(windowTargets.keys),
                                    onTargetChange: onTargetChange, onClose: game.finishGuidedTour)
                        .ignoresSafeArea(edges: .top)
                }
            }
    }
}
