import SwiftUI

struct FloatingDashboards: View {
    let game: Game
    let placement: PadPlacement

    var body: some View {
        GeometryReader { proxy in
            ForEach(game.dashboards, id: \.self) { panel in
                FloatingDashboard(game: game, panel: panel, available: proxy.size, placement: placement)
                    .onDisappear { placement.dashboards[panel] = nil }
            }
        }
    }
}

private struct FloatingDashboard: View {
    let game: Game
    let panel: Dashboard
    let available: CGSize
    let placement: PadPlacement
    @State private var size = CGSize(width: 248, height: 280)
    @GestureState private var translation = CGSize.zero

    // Store fractions of the usable travel so a panel stays on-screen when rotated.
    private var travel: CGSize {
        CGSize(width: max(0, available.width - size.width - 144),
               height: max(0, available.height - size.height - 76))
    }

    private var origin: CGPoint {
        if let saved = game.panelOrigins[panel] { return saved }
        switch panel {
        case .resources: return CGPoint(x: 1, y: 0)
        case .people: return CGPoint(x: 1, y: 1)
        case .finance: return .zero
        case .operatingCosts: return CGPoint(x: 0, y: 1)
        case .economy: return CGPoint(x: 0.5, y: 0)
        case .sustainability: return CGPoint(x: 0.5, y: 1)
        }
    }

    private func position(_ delta: CGSize) -> CGPoint {
        CGPoint(x: min(travel.width, max(0, origin.x * travel.width + delta.width)),
                y: min(travel.height, max(0, origin.y * travel.height + delta.height)))
    }

    var body: some View {
        let point = position(translation)
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                    Text(panel.rawValue).font(.subheadline.bold())
                        .accessibilityIdentifier("dashboard.title." + panel.rawValue)
                    Spacer()
                }
                .frame(height: 36).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .updating($translation) { drag, state, _ in state = drag.translation }
                    .onEnded { drag in
                        let point = position(drag.translation)
                        game.panelOrigins[panel] = CGPoint(x: point.x / max(1, travel.width),
                                                          y: point.y / max(1, travel.height))
                    })
                Button {
                    game.setDashboard(panel, open: false)
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close " + panel.rawValue)
            }
            DashboardContents(panel: panel, city: game.city)
        }
        .padding(.horizontal, 12).padding(.bottom, 11).padding(.top, 2)
        .frame(width: 248)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .contentShape(Rectangle())
        .onTapGesture { game.setDashboard(panel, open: true) }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            placement.dashboards[panel] = $0
        }
        .offset(x: point.x + 72, y: point.y + 60)
    }
}

struct LayerLegend: View {
    let game: Game

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                title.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                legend.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                closeButton
            }
            VStack(spacing: 3) {
                HStack {
                    title
                    Spacer(minLength: 0)
                    closeButton
                }
                legend.fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .frame(maxWidth: 760)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .contentShape(Rectangle()).onTapGesture {}
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("layer.legend")
    }

    private var title: some View {
        HStack {
            Text(game.layer.rawValue).font(.subheadline.bold())
            if game.layer == .transitCapacity {
                TransitCapacityPicker(game: game).labelsHidden()
            }
        }
    }

    private var legend: some View {
        Text(game.layer.legend.replacingOccurrences(of: "\n", with: "   ·   "))
            .font(.caption)
            .multilineTextAlignment(.center)
    }

    private var closeButton: some View {
        Button {
            game.legendHidden = true
        } label: {
            Image(systemName: "xmark.circle.fill").font(.title3).frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close legend")
    }
}
