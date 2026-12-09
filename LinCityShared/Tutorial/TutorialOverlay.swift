import SwiftUI
#if os(iOS)
import UIKit
#endif

struct TutorialNote {
    let prose: LocalizedStringKey
    var target: String?
}

struct TutorialTargetBounds: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

extension View {
    func tutorialTarget(_ id: String?) -> some View {
        anchorPreference(key: TutorialTargetBounds.self, value: .bounds) { bounds in
            id.map { [$0: bounds] } ?? [:]
        }
    }
}

/// Presents a sequence of notes over an inactive screen.
struct TutorialOverlay: View {
    let notes: [TutorialNote]
    let targets: [String: Anchor<CGRect>]
    var windowTargets: [String: CGRect] = [:]
    var targetsWithSeparateHighlight: Set<String> = []
    var onTargetChange: (String?) -> Void = { _ in }
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @AccessibilityFocusState private var proseFocused: Bool
    @State private var index = 0
    @State private var proseOpacity = 1.0
    @State private var isChangingNote = false
    @State private var isClosing = false
    @State private var hasPresentedCloud = false
    @State private var drawingCue: DrawingCue?
    @State private var textSizes: [Int: [Int: CGSize]] = [:]

    private struct DrawingCue: Equatable {
        let note: Int
        let target: String?
    }

    private struct BubbleSize {
        let cloud: CGSize
        let prose: CGSize
        let overflow: CGFloat

        var aspectError: CGFloat { abs(log((cloud.width / cloud.height) / 1.5)) }
    }

    private let sideRoom: CGFloat = 63
    private let topRoom: CGFloat = 42
    private static let cloudMotionDuration = 0.34
    private static let dismissalDuration = 0.20

    private var scrimMotion: Animation? {
        guard !reduceMotion else { return nil }
        return isClosing ? .easeInOut(duration: Self.dismissalDuration)
                         : .easeOut(duration: Self.cloudMotionDuration)
    }

    private var isLast: Bool { index == notes.count - 1 }
    private var paper: Color {
        colorScheme == .dark ? Color(red: 0.19, green: 0.16, blue: 0.26)
                             : Color(red: 0.99, green: 0.975, blue: 1)
    }
    private var outline: Color {
        colorScheme == .dark ? Color(red: 0.77, green: 0.69, blue: 0.91)
                             : Color(red: 0.39, green: 0.28, blue: 0.57)
    }

    var body: some View {
        if !notes.isEmpty { overlay }
    }

    private var overlay: some View {
        GeometryReader { geometry in
            let available = geometry.size
            let textWidth = max(1, min(418, available.width - 28 - 2 * sideRoom))
            let maxTextHeight = max(1, available.height - 28 - 2 * topRoom)
            let widths = [0.55, 0.66, 0.77, 0.88, 1.0].map { fraction in
                min(textWidth, max(118, floor(textWidth * fraction)))
            }
            let targetID = notes.indices.contains(index) ? notes[index].target : nil
            let origin = geometry.frame(in: .global).origin
            let resolved = targets.mapValues { geometry[$0] }.merging(windowTargets.mapValues {
                $0.offsetBy(dx: -origin.x, dy: -origin.y)
            }) { local, _ in local }
            let target = targetID.flatMap { resolved[$0] }
            let highlightedSeparately = targetID.map { targetsWithSeparateHighlight.contains($0) } ?? false
            let size = notes.indices.contains(index)
                ? bubbleSize(textWidth: textWidth, maxTextHeight: maxTextHeight) : nil
            let nextCue = size != nil && !isChangingNote && !isClosing
                ? DrawingCue(note: index, target: target == nil ? nil : targetID) : nil
            let activeCue = reduceMotion ? nextCue : drawingCue
            let revealedTarget = !isClosing && (hasPresentedCloud || reduceMotion) ? targetID : nil
            let placement = size.map { placement(for: $0.cloud, in: available, target: target) }
            let scrollingProse = size.flatMap { size in
                size.overflow > 0 ? placement?.cloud.insetBy(dx: sideRoom,
                                                              dy: (size.cloud.height - size.prose.height) / 2) : nil
            }

            ZStack {
                scrim(in: geometry, targets: resolved, revealing: highlightedSeparately ? nil : revealedTarget)
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture {}
                    .accessibilityHidden(true)

                if let size, let placement {
                    if let mark = placement.mark, !isChangingNote, !isClosing {
                        TutorialInk(arrow: mark.arrow, ring: highlightedSeparately ? Path() : mark.ring,
                                    hasStarted: activeCue == nextCue)
                            .id(index)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    bubble(size: size.cloud, proseWidth: size.prose.width, proseHeight: size.prose.height,
                           scrolling: size.overflow > 0)
                        .position(x: placement.cloud.midX, y: placement.cloud.midY)
                }
            }
            .onChange(of: targetID, initial: true) { _, id in onTargetChange(id) }
            .simultaneousGesture(swipe(reserving: scrollingProse))
            .task(id: nextCue) {
                guard let nextCue else { return }
                // Lay out the ink before starting its stroke. The first cloud
                // has no prior position, so reveal its opening on arrival.
                try? await Task.sleep(for: .milliseconds(25))
                guard !Task.isCancelled else { return }
                if !hasPresentedCloud {
                    hasPresentedCloud = true
                    if !reduceMotion, nextCue.target != nil {
                        try? await Task.sleep(for: .seconds(Self.cloudMotionDuration))
                        guard !Task.isCancelled else { return }
                    }
                }
                drawingCue = nextCue
            }
            .background(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(notes.indices, id: \.self) { note in
                        ForEach(widths.indices, id: \.self) { sample in
                            prose(note)
                                .fixedSize(horizontal: false, vertical: true)
                                .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
                                    textSizes[note, default: [:]][sample] = size
                                }
                                .frame(width: widths[sample])
                        }
                    }
                }
                .hidden()
                .accessibilityHidden(true)
            }
        }
        .background { keyboardControls }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .task(id: isClosing) {
            guard isClosing else { return }
            try? await Task.sleep(for: .seconds(Self.dismissalDuration))
            guard !Task.isCancelled else { return }
            onClose()
        }
    }

    @ViewBuilder private var keyboardControls: some View {
        #if os(iOS)
        TutorialKeyCommands(previous: { move(to: index - 1) }, advance: advance)
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
        #else
        Button(action: advance) { Color.clear.frame(width: 0, height: 0) }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .disabled(isChangingNote || isClosing)
            .accessibilityHidden(true)
        #endif
    }

    private func swipe(reserving scrollArea: CGRect?) -> some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if abs(dx) >= 48, abs(dx) > abs(dy) * 1.25 {
                    if dx < 0 { advance() } else { move(to: index - 1) }
                } else if dy <= -48, -dy > abs(dx) * 1.25,
                          scrollArea?.contains(value.startLocation) != true {
                    close()
                }
            }
    }

    private func scrim(in geometry: GeometryProxy, targets: [String: CGRect], revealing targetID: String?) -> some View {
        let insets = geometry.safeAreaInsets
        let left = layoutDirection == .leftToRight ? insets.leading : insets.trailing
        // The anchor is in the safe area's coordinates. Extend only the
        // outer rectangle so the opening stays aligned with its target.
        let bounds = CGRect(x: -left, y: -insets.top,
                            width: geometry.size.width + insets.leading + insets.trailing,
                            height: geometry.size.height + insets.top + insets.bottom)
        return ZStack {
            Path(bounds).fill(.black)
            ForEach(targets.keys.sorted(), id: \.self) { id in
                if let target = targets[id] {
                    let open = id == targetID
                    let padding = TutorialTargetOpening.padding
                    TutorialTargetOpening()
                        .fill(.black)
                        .frame(width: target.width + 2 * padding, height: target.height + 2 * padding)
                        .scaleEffect(open ? 1 : 0)
                        .animation(scrimMotion, value: open)
                        .position(x: target.midX, y: target.midY)
                        .blendMode(.destinationOut)
                }
            }
        }
        .compositingGroup()
        .opacity(colorScheme == .dark ? 0.55 : 0.32)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func prose(_ note: Int) -> some View {
        Text(notes[note].prose)
            .font(.system(.body, design: .rounded).weight(.medium))
            .multilineTextAlignment(.center)
    }

    private func bubbleSize(textWidth: CGFloat, maxTextHeight: CGFloat) -> BubbleSize? {
        textSizes[index]?.values.map { measured in
            let prose = CGSize(width: min(textWidth, max(118, ceil(measured.width) + 2)),
                              height: min(maxTextHeight, ceil(measured.height)))
            let width = prose.width + 2 * sideRoom
            let minimumHeight = max(118, prose.height + 2 * topRoom)
            // A little breathing room helps a short note without stretching it.
            let height = max(minimumHeight, min(width / 1.5, minimumHeight + 24, maxTextHeight + 2 * topRoom))
            return BubbleSize(cloud: CGSize(width: width, height: height), prose: prose,
                              overflow: max(0, measured.height - maxTextHeight))
        }.min {
            if $0.overflow != $1.overflow { return $0.overflow < $1.overflow }
            if $0.aspectError != $1.aspectError { return $0.aspectError < $1.aspectError }
            return $0.cloud.width < $1.cloud.width
        }
    }

    private func placement(for size: CGSize, in available: CGSize, target: CGRect?) -> (cloud: CGRect, mark: TutorialArrow?) {
        let lift = min(54, max(0, (available.height - size.height) / 4))
        let centered = CGRect(x: (available.width - size.width) / 2,
                              y: (available.height - size.height) / 2 - lift,
                              width: size.width, height: size.height)
        let visible = CGRect(origin: .zero, size: available)
        guard let target, !target.isEmpty, visible.contains(target) else { return (centered, nil) }

        let marginX = max(14, min(76, available.width * 0.075, (available.width - size.width) / 2))
        let marginY = max(14, min(76, available.height * 0.12, (available.height - size.height) / 2))
        let preferred = CGPoint(x: centered.midX * 0.62 + target.midX * 0.38,
                                y: centered.midY * 0.62 + target.midY * 0.38)
        let margins = [visible.insetBy(dx: marginX, dy: marginY), visible.insetBy(dx: 14, dy: 14)]
        for safe in margins {
            let strategies: [(gap: CGFloat, shift: CGFloat)] = [(52, 0), (82, 0), (52, -64), (52, 64), (112, 0)]
            var seen: Set<CGRect> = []
            var best: (cloud: CGRect, arrow: TutorialArrow, score: CGFloat)?
            for (gap, shift) in strategies {
                let x = min(max(safe.minX, preferred.x + shift - size.width / 2), safe.maxX - size.width)
                let y = min(max(safe.minY, preferred.y + shift - size.height / 2), safe.maxY - size.height)
                let candidates = [
                    CGPoint(x: x, y: max(y, target.maxY + gap)),
                    CGPoint(x: x, y: min(y, target.minY - gap - size.height)),
                    CGPoint(x: max(x, target.maxX + gap), y: y),
                    CGPoint(x: min(x, target.minX - gap - size.width), y: y)
                ]
                for origin in candidates {
                    let cloud = CGRect(origin: origin, size: size)
                    guard safe.contains(cloud), seen.insert(cloud).inserted else { continue }
                    let distance = hypot(cloud.midX - preferred.x, cloud.midY - preferred.y) * 0.38
                    if let best, distance >= best.score { continue }
                    guard let arrow = TutorialArrow.best(from: cloud, to: target, in: visible) else { continue }
                    let score = distance + arrow.score
                    if best.map({ score < $0.score }) ?? true { best = (cloud, arrow, score) }
                }
            }
            if let best { return (best.cloud, best.arrow) }
        }
        return (centered, nil)
    }

    private func bubble(size: CGSize, proseWidth: CGFloat, proseHeight: CGFloat, scrolling: Bool) -> some View {
        let cloud = TutorialCloud(width: size.width, height: size.height)
        return ZStack {
            cloud
                .fill(paper)
                .shadow(color: .black.opacity(0.25), radius: 15, y: 7)
                .overlay { cloud.stroke(outline, lineWidth: 2.5) }
                .accessibilityHidden(true)

            Group {
                if scrolling {
                    ScrollView { prose(index).frame(maxWidth: .infinity) }
                        .id(index)
                } else {
                    prose(index)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: proseWidth, height: proseHeight)
            .opacity(proseOpacity)
            .accessibilityHidden(proseOpacity == 0)
            .accessibilityFocused($proseFocused)
            .onAppear { proseFocused = true }
            .onChange(of: proseOpacity) { _, opacity in
                if opacity == 1 { proseFocused = true }
            }
            .onChange(of: index) {
                if reduceMotion { proseFocused = true }
            }

            HStack(spacing: 0) {
                if index > 0 {
                    navigationButton("Previous tip", icon: "arrow.left", id: "tutorial-back") {
                        move(to: index - 1)
                    }
                    #if os(macOS)
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    #endif
                }
                Spacer(minLength: 0)
                if isLast {
                    navigationButton("Close tutorial", icon: "xmark", id: "tutorial-close", action: close)
                        #if os(macOS)
                        .keyboardShortcut(.rightArrow, modifiers: [])
                        #endif
                } else {
                    navigationButton("Next tip", icon: "arrow.right", id: "tutorial-next", action: advance)
                        #if os(macOS)
                        .keyboardShortcut(.rightArrow, modifiers: [])
                        #endif
                }
            }
            .padding(.horizontal, 6)
            .disabled(isChangingNote || isClosing)
        }
        .frame(width: size.width, height: size.height)
    }

    private func advance() {
        guard !isChangingNote, !isClosing else { return }
        if isLast { close() } else { move(to: index + 1) }
    }

    private func move(to note: Int) {
        guard !isChangingNote, !isClosing, notes.indices.contains(note), textSizes[note] != nil else { return }
        if reduceMotion {
            index = note
            return
        }

        isChangingNote = true
        withAnimation(.easeOut(duration: 0.09), completionCriteria: .logicallyComplete) {
            proseOpacity = 0
        } completion: {
            withAnimation(.easeOut(duration: Self.cloudMotionDuration), completionCriteria: .logicallyComplete) {
                index = note
            } completion: {
                withAnimation(.easeIn(duration: 0.12)) { proseOpacity = 1 }
                isChangingNote = false
            }
        }
    }

    private func close() {
        guard !isClosing else { return }
        if reduceMotion {
            onClose()
        } else {
            isClosing = true
        }
    }

    private func navigationButton(_ title: LocalizedStringKey, icon: String, id: String,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(outline)
                .frame(width: 38, height: 38)
                .background {
                    Circle()
                        .fill(paper.mix(with: outline, by: 0.10))
                        .overlay { Circle().strokeBorder(outline, lineWidth: 2) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

#if os(iOS)
private struct TutorialKeyCommands: UIViewRepresentable {
    let previous: () -> Void
    let advance: () -> Void

    func makeUIView(context: Context) -> Responder { Responder() }

    func updateUIView(_ view: Responder, context: Context) {
        view.previous = previous
        view.advance = advance
    }

    final class Responder: UIView {
        var previous: (() -> Void)?
        var advance: (() -> Void)?

        override var canBecomeFirstResponder: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { becomeFirstResponder() }
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

        override var keyCommands: [UIKeyCommand]? {
            [
                command(UIKeyCommand.inputLeftArrow, action: #selector(goBack)),
                command(UIKeyCommand.inputRightArrow, action: #selector(goForward)),
                command(" ", action: #selector(goForward))
            ]
        }

        private func command(_ input: String, action: Selector) -> UIKeyCommand {
            let command = UIKeyCommand(input: input, modifierFlags: [], action: action)
            command.wantsPriorityOverSystemBehavior = true
            command.allowsAutomaticMirroring = false
            return command
        }

        @objc private func goBack() { previous?() }
        @objc private func goForward() { advance?() }
    }
}
#endif

private nonisolated struct TutorialTargetOpening: Shape {
    static let padding: CGFloat = 16

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radiusX = rect.width / 2
        let radiusY = rect.height / 2
        let handleX = handle(for: radiusX)
        let handleY = handle(for: radiusY)

        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + x, y: center.y + y)
        }

        return Path { path in
            path.move(to: point(0, -radiusY))
            path.addCurve(to: point(radiusX, 0), control1: point(handleX, -radiusY),
                          control2: point(radiusX, -handleY))
            path.addCurve(to: point(0, radiusY), control1: point(radiusX, handleY),
                          control2: point(handleX, radiusY))
            path.addCurve(to: point(-radiusX, 0), control1: point(-handleX, radiusY),
                          control2: point(-radiusX, handleY))
            path.addCurve(to: point(0, -radiusY), control1: point(-radiusX, -handleY),
                          control2: point(-handleX, -radiusY))
            path.closeSubpath()
        }
    }

    private func handle(for radius: CGFloat) -> CGFloat {
        // Use an ellipse for small targets. Extend each handle as needed
        // so the cubic midpoint clears the corresponding target corner.
        let corner = radius - Self.padding + 1
        return max(radius * 0.5523, (8 * corner - 4 * radius) / 3)
    }
}

/// The same twelve joints and cubic segments are used at every size.
nonisolated struct TutorialCloud: Shape {
    var width: CGFloat
    var height: CGFloat

    // Clockwise from the lower-right shoulder. The middle of the bottom
    // edge uses shallower lobes, and the upper lobes lean off center.
    private static let joints: [(x: CGFloat, y: CGFloat, bulge: CGFloat)] = [
        (0.433, 0.155, 0.33), (0.340, 0.317, 0.24), (0.145, 0.401, 0.10),
        (-0.198, 0.395, 0.16), (-0.358, 0.335, 0.25), (-0.438, 0.141, 0.31),
        (-0.421, -0.175, 0.26), (-0.365, -0.303, 0.37), (-0.196, -0.397, 0.38),
        (0.146, -0.422, 0.33), (0.350, -0.329, 0.30), (0.445, -0.185, 0.36)
    ]

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(width, height) }
        set { (width, height) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let points = Self.joints.map { joint in
            CGPoint(x: rect.midX + joint.x * width, y: rect.midY + joint.y * height)
        }
        return Path { path in
            path.move(to: points[0])
            for index in points.indices {
                let start = points[index]
                let end = points[(index + 1) % points.count]
                let dx = end.x - start.x
                let dy = end.y - start.y
                let length = hypot(dx, dy)
                let bulge = min(length * Self.joints[index].bulge, min(width, height) * 0.14)
                let liftX = dy / length * bulge
                let liftY = -dx / length * bulge
                path.addCurve(to: end,
                              control1: CGPoint(x: start.x + dx * 0.18 + liftX, y: start.y + dy * 0.18 + liftY),
                              control2: CGPoint(x: end.x - dx * 0.18 + liftX, y: end.y - dy * 0.18 + liftY))
            }
            path.closeSubpath()
        }
    }
}
