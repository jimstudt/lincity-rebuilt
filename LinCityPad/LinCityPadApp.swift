import CitySimulation
import SwiftUI

@main struct LinCityPadApp: App {
    @State private var game = Game.running()
    var body: some Scene {
        WindowGroup {
            PadCity(game: game)
        }
    }
}

struct PadCity: View {
    @Bindable var game: Game
    @State private var placement = PadPlacement()

    var body: some View {
        ZStack {
            TouchMap(game: game, placement: placement)
                .overlay { HousingDiagnosticOverlay(game: game) }
                .overlay { DemolitionOverlay(game: game) }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: { frame in
                    placement.map = frame
                    game.camera.size = frame.size
                    game.camera.keepFocusOnMap()
                }
                .overlay { TileInspectionOverlay(game: game) }
                .ignoresSafeArea()
            FloatingDashboards(game: game, placement: placement)
            VStack(spacing: 8) {
                CityHeader(game: game)
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .global)
                    } action: {
                        placement.header = $0
                    }
                Spacer()
                if game.layer != .normal && !game.legendHidden {
                    LayerLegend(game: game)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { placement.legend = $0 }
                        .onDisappear { placement.legend = .zero }
                        .padding(.horizontal, 56)
                }
                if game.tool != .inspect {
                    BuildConfirmation(game: game)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .global)
                        } action: {
                            placement.confirmation = $0
                        }
                        .onDisappear { placement.confirmation = .zero }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            InspectorRail(game: game, placement: placement)
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    placement.panel = $0
                }
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if game.left || game.showsGuidedTour {
                ConstructionRail(game: game, placement: placement)
            }
        }
        .statusBarHidden(true)
        .cityGuidedTour(game: game)
        .sheet(item: Binding(
            get: { game.dialog?.usesFullScreenOnPad == true ? nil : game.dialog },
            set: { if $0 == nil && game.dialog?.usesFullScreenOnPad != true { game.dismiss() } }
        )) { dialog in
            if dialog == .classicTiles {
                GameSheet(game: game, dialog: dialog)
                    .frame(idealWidth: 430)
                    .presentationSizing(.fitted)
                    .interactiveDismissDisabled()
            } else {
                GameSheet(game: game, dialog: dialog).interactiveDismissDisabled()
            }
        }
        .fullScreenCover(item: Binding(
            get: { game.dialog?.usesFullScreenOnPad == true ? game.dialog : nil },
            set: { if $0 == nil && game.dialog?.usesFullScreenOnPad == true { game.dismiss() } }
        )) { dialog in
            if dialog == .buildingAtlas || dialog == .help {
                BuildingAtlasView(game: game, start: dialog == .help ? .topic(.welcome) : .building(.residenceLL))
            } else {
                CityReportView(city: game.city, cityName: game.session.name, close: { game.dismiss() })
            }
        }
        .modifier(CityAnnouncements(game: game))
        .modifier(SessionLifecycle(game: game))
        .task { await game.monitorLibrary() }
        .task {
            while !Task.isCancelled {
                let start = ContinuousClock.now
                await game.tick(start)
                try? await Task.sleep(until: start + .milliseconds(33), clock: .continuous)
            }
        }
    }
}

private struct CityHeader: View {
    let game: Game

    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 48, height: 48).allowsHitTesting(false)
            Spacer(minLength: 0)
            CityStatus(city: game.city, showsUnhousedWarning: game.showsUnhousedWarning)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 22).frame(minHeight: 46)
                .glassEffect(.regular, in: .capsule)
                .contentShape(Capsule()).onTapGesture {}
                .layoutPriority(1)
            Spacer(minLength: 0)
            Menu {
                Button("Save City", systemImage: "square.and.arrow.down") { game.present(.save) }
                Button("Saved Cities", systemImage: "folder") { game.present(.library) }
                Button("New City", systemImage: "plus") { game.present(.new) }
                Divider()
                Button(
                    game.left ? "Hide Construction Tools" : "Show Construction Tools",
                    systemImage: "sidebar.left"
                ) { game.left.toggle() }
                Button("Survey Coal", systemImage: "magnifyingglass") { game.requestCoalSurvey() }
                    .disabled(game.city.world.isSurveyed)
                Button("Fit City", systemImage: "arrow.up.left.and.arrow.down.right") {
                    game.clearPreview()
                    game.camera.zoom(0)
                }
                Menu("Tile Set", systemImage: "square.grid.2x2") { TileSetPicker(game: game) }
                #if DEBUG
                Divider()
                Button("Add 1,000,000 Credits (Testing)", systemImage: "banknote") { game.addTestingCredits() }
                Button("Unlock Next Tech Level (Testing)", systemImage: "lock.open") { game.unlockNextTestingTechnology() }
                    .disabled(game.city.nextTestingTechnology == nil)
                Button("Reset Guided Tour (Testing)", systemImage: "arrow.counterclockwise") {
                    game.resetGuidedTourPreference()
                }
                #endif
                Divider()
                ContactSupportButton()
            } label: {
                Label("City menu", systemImage: "ellipsis").labelStyle(.iconOnly)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            Button { game.present(.help) } label: {
                Label("Help", systemImage: "questionmark.circle").labelStyle(.iconOnly)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("toolbar.help")
            .cityTourTarget(.help)
        }
    }
}
