import AppKit
import CitySimulation
import SwiftUI

struct LayerPicker: View {
    let game: Game
    var body: some View {
        Picker("Map layer", selection: Binding(get: { game.layer }, set: game.show)) {
            ForEach(Layer.allCases, id: \.self) { layer in
                Text(layer.rawValue).tag(layer).disabled(!game.canShow(layer))
            }
        }.pickerStyle(.menu).labelsHidden().help(game.layer.legend)
    }
}

struct Inspector: View {
    @Environment(\.openWindow) private var openWindow
    let game: Game

    // SwiftUI can lay out the document at full width even with the legacy AppKit scroller.
    private static let scrollbarInset = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) + 6

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent("Map layer") { LayerPicker(game: game) }
            HStack(spacing: 8) {
                Button("City Report", systemImage: "chart.xyaxis.line") { openWindow(id: "city-report") }
                Button("Survey Coal", systemImage: "magnifyingglass") { game.requestCoalSurvey() }
                    .disabled(game.city.world.isSurveyed)
            }
            .controlSize(.small)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    DisclosureGroup(isExpanded: Binding(
                        get: { game.overviewExpanded }, set: { game.overviewExpanded = $0 }
                    )) {
                        Overview(game: game).padding(.top, 6)
                    } label: {
                        Label("Mini-map", systemImage: "map").font(.headline)
                    }
                    ForEach(Dashboard.allCases, id: \.self) { panel in
                        Divider()
                        DisclosureGroup(isExpanded: Binding(
                            get: { game.dashboards.contains(panel) },
                            set: { game.setDashboard(panel, open: $0) }
                        )) {
                            DashboardContents(panel: panel, city: game.city).padding(.top, 6)
                        } label: {
                            Label(panel.rawValue, systemImage: panel.symbol).font(.headline)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(InspectorScroller())
                .padding(.trailing, Self.scrollbarInset)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.visible)
        }
        .padding(14)
        .frame(width: 285 + Self.scrollbarInset)
        .background(.bar)
    }
}

/// Reserve the AppKit scrollbar gutter even when every section fits.
struct InspectorScroller: NSViewRepresentable {
    func makeNSView(context: Context) -> ScrollViewProbe { ScrollViewProbe() }

    func updateNSView(_ view: ScrollViewProbe, context: Context) {
        view.keepGutter()
    }

    final class ScrollViewProbe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            keepGutter()
        }

        func keepGutter() {
            guard let scrollView = enclosingScrollView else { return }
            if scrollView.scrollerStyle != .legacy { scrollView.scrollerStyle = .legacy }
            if scrollView.autohidesScrollers { scrollView.autohidesScrollers = false }
        }
    }
}

struct OverviewMap: NSViewRepresentable {
    let game: Game
    func makeNSView(context: Context) -> MapSurface { MapSurface(game: game, overview: true) }
    func updateNSView(_ view: MapSurface, context: Context) {
        _ = (game.session, game.camera, game.layer, game.transitResource, game.tileSetChoice)
        view.requestRedraw()
    }
}

struct Overview: View {
    let game: Game
    var body: some View {
        OverviewMap(game: game)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                GeometryReader { proxy in
                    Color.clear.contentShape(Rectangle()).onTapGesture { p in
                        let site = Position(
                            Int(100 * p.x / proxy.size.width), Int(100 * p.y / proxy.size.height))
                        if site.isOnMap { game.camera.center(on: site) }
                    }
                }
            }.accessibilityLabel("Overview map")
    }
}
