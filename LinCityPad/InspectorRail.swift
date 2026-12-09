import CitySimulation
import SwiftUI

struct InspectorRail: View {
    let game: Game
    let placement: PadPlacement

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                SlidePicker(
                    title: "Layers", identifier: "panel.Layers", symbol: "square.3.layers.3d",
                    value: game.layer.rawValue, placement: placement,
                    choices: Layer.allCases.map { layer in
                        SlidePicker.Choice(title: layer.rawValue, id: "layer.open." + layer.rawValue,
                                           symbol: layer == game.layer ? "checkmark" : nil,
                                           enabled: game.canShow(layer)) { game.show(layer) }
                    })

                SlidePicker(
                    title: "Panels", identifier: "panel.Dashboard", symbol: "rectangle.on.rectangle",
                    placement: placement,
                    choices: Dashboard.allCases.map { panel in
                        SlidePicker.Choice(title: panel.rawValue, id: "dashboard.open." + panel.rawValue,
                                           symbol: panel.symbol) {
                            game.logExpanded = false
                            game.setDashboard(panel, open: true)
                        }
                    })

                Button {
                    game.present(.reports)
                } label: {
                    playbackIcon("chart.xyaxis.line")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("City Report")
                .accessibilityIdentifier("panel.Reports")
                PadLogButton(game: game, placement: placement)
                    .zIndex(1)
            }
            .cityTourTarget(.information)
            .zIndex(1)
            Capsule()
                .fill(.primary.opacity(0.25))
                .frame(width: 26, height: 1)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                speedPicker.disabled(game.city.routePreview != nil)
                Button(action: game.togglePause) {
                    playbackIcon(game.city.clock.isPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(game.city.clock.isPaused ? "Resume" : "Pause")
                .disabled(game.city.routePreview != nil)
            }
            .cityTourTarget(.playback)
        }
    }

    private var speedPicker: some View {
        let clock = game.city.clock
        return SlidePicker(
            title: "Speed", identifier: "playback.speed",
            value: clock.speedMultiplierLabel(for: clock.speed), placement: placement,
            choices: SimulationClock.Speed.allCases.map { speed in
                SlidePicker.Choice(title: "\(speed.rawValue.capitalized) · \(clock.speedMultiplierLabel(for: speed))",
                                   id: "speed.open." + speed.rawValue,
                                   symbol: speed == clock.speed ? "checkmark" : nil) {
                    game.speed(speed)
                }
            })
    }

    private func playbackIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .frame(width: 50, height: 50)
            .glassEffect(.regular.interactive(), in: .circle)
            .contentShape(Circle())
    }

}

/// A press opens the menu immediately. A tap leaves it open for a second tap.
private struct SlidePicker: View {
    struct Choice: Identifiable {
        let title: String
        let id: String
        var symbol: String?
        var enabled = true
        let action: () -> Void
    }

    let title: String
    let identifier: String
    var symbol: String?
    var value = ""
    let placement: PadPlacement

    private var bounds: CGRect { placement.map }
    let choices: [Choice]

    @State private var anchor = CGRect.zero
    @State private var open = false
    @State private var touchInProgress = false
    @State private var startedOpen = false
    @State private var cancelled = false
    @State private var highlighted: String?
    @GestureState private var tracking = false

    private let rowHeight: CGFloat = 38

    private var menuRect: CGRect {
        let width: CGFloat = 192
        let height = CGFloat(choices.count) * rowHeight
        return CGRect(x: anchor.minX - width - 8,
                      y: min(max(anchor.midY - height / 2, bounds.minY + 8), bounds.maxY - height - 8),
                      width: width, height: height)
    }

    var body: some View {
        Group {
            if let symbol {
                Image(systemName: symbol)
            } else {
                Text(value).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            }
        }
            .font(.title3.weight(.semibold))
            .frame(width: 50, height: 50)
            .glassEffect(.regular.tint(open ? .accentColor.opacity(0.55) : nil).interactive(), in: .circle)
            .contentShape(Circle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor = $0 }
            .highPriorityGesture(gesture)
            .accessibilityLabel(title)
            .accessibilityValue(value)
            .accessibilityIdentifier(identifier)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open.toggle() }
            .overlay(alignment: .topLeading) {
                if open {
                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { close() }
                            .accessibilityHidden(true)
                        menu.position(x: menuRect.midX - bounds.minX, y: menuRect.midY - bounds.minY)
                    }
                    .frame(width: bounds.width, height: bounds.height)
                    .offset(x: bounds.minX - anchor.minX, y: bounds.minY - anchor.minY)
                }
            }
            .zIndex(open ? 10 : 0)
            .onChange(of: tracking) { _, active in
                if !active && touchInProgress { close(); touchInProgress = false }
            }
    }

    private var menu: some View {
        VStack(spacing: 0) {
            ForEach(choices) { choice in
                Button { choose(choice) } label: {
                    HStack {
                        Text(choice.title)
                        Spacer()
                        if let symbol = choice.symbol { Image(systemName: symbol) }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: rowHeight)
                    .background(highlighted == choice.id ? Color.accentColor.opacity(0.35) : .clear,
                                in: .rect(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!choice.enabled)
                .accessibilityIdentifier(choice.id)
            }
        }
        .font(.subheadline)
        .frame(width: menuRect.width)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .accessibilityAction(.escape) { close() }
    }

    private func choice(at point: CGPoint) -> Choice? {
        guard menuRect.contains(point) else { return nil }
        let item = choices[Int((point.y - menuRect.minY) / rowHeight)]
        return item.enabled ? item : nil
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($tracking) { _, active, _ in active = true }
            .onChanged { value in
                if !touchInProgress {
                    touchInProgress = true
                    startedOpen = open
                    cancelled = false
                    open = true
                }
                if value.location.x >= bounds.maxX - 5 {
                    cancelled = true
                    close()
                }
                if !cancelled { highlighted = choice(at: value.location)?.id }
            }
            .onEnded { value in
                touchInProgress = false
                if cancelled || value.location.x >= bounds.maxX - 5 {
                    close()
                } else if let choice = choice(at: value.location) {
                    choose(choice)
                } else if abs(value.translation.width) < 8 && abs(value.translation.height) < 8 {
                    if startedOpen { close() }
                } else { close() }
            }
    }

    private func close() {
        open = false
        highlighted = nil
    }

    private func choose(_ choice: Choice) {
        close()
        choice.action()
    }
}
