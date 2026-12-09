import AppKit
import CitySimulation
import CityStorage
import SwiftUI

@main struct LinCityApp: App {
    @State private var game = Game.running()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("LinCity Rebuilt", id: "city") {
            GameWindow(game: game)
                .frame(minWidth: 1000, minHeight: 640)
                .windowDismissBehavior(.disabled)
        }
        .defaultSize(width: 1380, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Group {
                    Button("New City…") { presentCityDialog(.new) }.keyboardShortcut("n")
                    Button("Saved Cities…") { presentCityDialog(.library) }.keyboardShortcut("o")
                    Button("Save City…") { presentCityDialog(.save) }.keyboardShortcut("s")
                }.disabled(game.showsGuidedTour)
            }
            CommandGroup(replacing: .appSettings) {}
            CommandGroup(replacing: .help) {
                Group {
                    Button("LinCity Rebuilt Help") { game.openHelp(.topic(.welcome), using: openWindow) }.keyboardShortcut("/")
                    Button("Building Atlas") { game.openHelp(.building(.residenceLL), using: openWindow) }
                    Divider()
                    ContactSupportButton()
                }.disabled(game.showsGuidedTour)
            }
            CommandGroup(after: .toolbar) {
                MapViewCommands(game: game)
            }
            CommandGroup(replacing: .windowSize) {
                // Command-M belongs to View → Mini-map. Keep both window actions available.
                Button("Minimize") { NSApp.keyWindow?.performMiniaturize(nil) }
                Button("Zoom") { NSApp.keyWindow?.performZoom(nil) }
            }
            CommandMenu("City") {
                Group {
                    Button("Inspect") { game.choose(.inspect) }.keyboardShortcut("i", modifiers: [])
                    Button("Bulldoze") { game.choose(.demolish) }.keyboardShortcut("b", modifiers: [])
                    Button("City Report") { openWindow(id: "city-report") }.keyboardShortcut("r")
                    Divider()
                    Menu("Tile Set") { TileSetPicker(game: game) }
                    #if DEBUG
                    Divider()
                    Button("Add 1,000,000 Credits (Testing)") { game.addTestingCredits() }
                    Button("Unlock Next Tech Level (Testing)") { game.unlockNextTestingTechnology() }
                        .disabled(game.city.nextTestingTechnology == nil)
                    Button("Reset Guided Tour (Testing)") { game.resetGuidedTourPreference() }
                    #endif
                }.disabled(!game.acceptsMapKeys)
            }
        }
        Window("City Report", id: "city-report") {
            CityReportWindow(game: game)
                .frame(minWidth: 480, minHeight: 440)
        }
        .defaultSize(width: 960, height: 740)
        .restorationBehavior(.disabled)

        Window("LinCity Rebuilt Help", id: "help") {
            HelpWindow(game: game)
                .frame(minWidth: 480, minHeight: 430)
        }
        .defaultSize(width: 930, height: 640)
        .restorationBehavior(.disabled)
    }

    private func presentCityDialog(_ dialog: Dialog) {
        // Bring the single city window forward, including when it's minimized.
        openWindow(id: "city")
        game.present(dialog)
    }
}

private struct MapViewCommands: View {
    let game: Game

    var body: some View {
        Group {
            Button("Zoom In") { game.camera.zoom(1.25) }.keyboardShortcut("+")
            Button("Zoom Out") { game.camera.zoom(0.8) }.keyboardShortcut("-")
            Button("Fit City") { game.camera.zoom(0) }.keyboardShortcut("0")
            Divider()
            Menu("Overlay") {
                ForEach(Layer.allCases, id: \.self) { layer in
                    Toggle(layer.rawValue, isOn: Binding(
                        get: { game.layer == layer },
                        set: { _ in game.selectMapOverlay(layer) }
                    ))
                    .keyboardShortcut(layer.keyboardKey, modifiers: [])
                }
            }
            Toggle("Mini-map", isOn: Binding(
                get: { game.right && game.overviewExpanded },
                set: { visible in
                    if visible { game.right = true }
                    game.overviewExpanded = visible
                }
            )).keyboardShortcut("m")
        }
        .disabled(!game.acceptsMapKeys)
    }
}

private struct CityReportWindow: View {
    let game: Game
    @State private var snapshot: CitySession?

    var body: some View {
        Group {
            if let snapshot {
                CityReportView(city: snapshot.city, cityName: snapshot.name,
                               refresh: { self.snapshot = game.session })
            }
        }
        .onChange(of: game.reportRevision, initial: true) {
            snapshot = game.session
        }
    }
}

private struct HelpWindow: View {
    let game: Game
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        BuildingAtlasView(game: game, start: game.helpRequest.page) {
            dismissWindow(id: "help")
        }
        .id(game.helpRequest.id)
    }
}

struct GameWindow: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var game: Game
    @State private var dropArea = MapDropArea()
    @State private var helpFrame = CGRect.zero
    @State private var contentTop: CGFloat = 0
    @State private var tourTarget: String?

    // SwiftUI draws the tour in the content area. The native toolbar draws
    // its own ring, and the arrow ends directly below that toolbar item.
    private var tourWindowTargets: [String: CGRect] {
        guard !helpFrame.isEmpty else { return [:] }
        let tip = CGRect(x: helpFrame.midX - 1, y: max(contentTop, helpFrame.maxY) + 10, width: 2, height: 2)
        return [CityTourTarget.help.rawValue: tip]
    }

    var body: some View {
        HStack(spacing: 0) {
            if game.left || game.showsGuidedTour {
                Toolbox(game: game, dropArea: dropArea).frame(width: 232)
                Divider()
            }
            ZStack {
                CityMap(game: game, dropArea: dropArea)
                    .overlay { HousingDiagnosticOverlay(game: game) }
                    .overlay { DemolitionOverlay(game: game) }
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .global)
                    } action: {
                        dropArea.map = $0
                    }
                VStack {
                    MapControls(game: game)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .global)
                        } action: {
                            dropArea.controls = $0
                        }
                    Spacer()
                    Playback(game: game)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .global)
                        } action: {
                            dropArea.playback = $0
                        }
                }.padding(14)
            }.overlay { TileInspectionOverlay(game: game) }.clipped()
            if game.right {
                Divider()
                Inspector(game: game).frame(width: 285)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { contentTop = $0 }
        .overlay(alignment: .topLeading) {
            if let drag = game.drag, drag.origin == nil {
                GeometryReader { proxy in
                    let frame = proxy.frame(in: .global)
                    TileIcon(
                        kind: drag.kind, tileSet: game.tileSetChoice,
                        constructionTechnology: game.city.technology.level
                    )
                        .opacity(0.65)
                        .position(x: drag.location.x - frame.minX, y: drag.location.y - frame.minY)
                }
                .allowsHitTesting(false)
            }
        }
        .navigationTitle(game.session.name)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Construction", systemImage: "sidebar.left") { game.left.toggle() }
                    .help(game.left ? "Hide construction tools" : "Show construction tools")
                    .keyboardShortcut("l", modifiers: [.command, .option])
            }
            ToolbarItem(placement: .principal) {
                CityStatus(city: game.city, showsUnhousedWarning: game.showsUnhousedWarning)
                    .labelStyle(.titleAndIcon)
                    .padding(.horizontal, 14)
                    .help("City date, treasury, population, and warnings")
            }
            ToolbarItemGroup {
                Button("Saved Cities", systemImage: "folder") { game.present(.library) }
                    .help("Open Saved Cities")
                Button("Save City", systemImage: "square.and.arrow.down") { game.present(.save) }
                    .help("Save the current city")
                Button("Inspector", systemImage: "sidebar.right") { game.right.toggle() }
                    .help(game.right ? "Hide the inspector" : "Show the inspector")
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Button {
                    game.openHelp(.topic(.welcome), using: openWindow)
                } label: {
                    Label("Help", systemImage: "questionmark.circle")
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { helpFrame = $0 }
                        .overlay {
                            if game.showsGuidedTour, tourTarget == CityTourTarget.help.rawValue {
                                Circle().strokeBorder(.red, lineWidth: 2).frame(width: 25, height: 25)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }
                }
                .help("LinCity Rebuilt Help")
                .accessibilityIdentifier("toolbar.help")
            }
        }
        .cityGuidedTour(game: game, windowTargets: tourWindowTargets) { tourTarget = $0 }
        .sheet(item: $game.dialog) { dialog in
            GameSheet(game: game, dialog: dialog).interactiveDismissDisabled()
        }
        .onExitCommand {
            if game.showsGuidedTour {
                game.finishGuidedTour()
            } else {
                game.choose(.inspect)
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

struct Toolbox: View {
    @Bindable var game: Game
    let dropArea: MapDropArea
    @State private var search = ""
    @GestureState private var dragging = false

    private func placementGesture(for kind: BuildingKind) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { game.dragBuilding(kind, to: $0.location, in: dropArea) }
            .onEnded { game.dropBuilding(kind, at: $0.location, in: dropArea) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    game.choose(.inspect)
                } label: {
                    Label("Inspect", systemImage: "cursorarrow")
                        .frame(maxWidth: .infinity, minHeight: 26)
                }
                .tint(game.tool == .inspect ? .accentColor : .secondary)
                .accessibilityAddTraits(game.tool == .inspect ? .isSelected : [])
                .help("Return to the inspection pointer (I or Escape)")
                .cityTourTarget(.inspect)
                Button {
                    game.choose(.demolish)
                } label: {
                    Label("Bulldoze", systemImage: "hammer.fill")
                        .frame(maxWidth: .infinity, minHeight: 26)
                }
                .tint(game.tool == .demolish ? .red : .secondary)
                .accessibilityAddTraits(game.tool == .demolish ? .isSelected : [])
                .help("Bulldoze (B)")
                .cityTourTarget(.bulldoze)
            }
            .labelStyle(.titleAndIcon)
            .buttonStyle(.borderedProminent)
            .padding(.top, 12)
            Divider().padding(.vertical, -5)
            TextField("Find a building", text: $search).textFieldStyle(.roundedBorder)
            if case .build(let kind) = game.tool, kind.isTransport {
                Toggle("Replace other transport", isOn: $game.overwrite)
                    .onChange(of: game.overwrite) { _, _ in
                        if let route = game.city.routePreview { game.plan(route.requested) }
                    }
            }
            List {
                ForEach(search.isEmpty ? BuildingKind.groups : BuildingKind.categories, id: \.0) { group in
                    let tools = group.1.filter {
                        search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                    }
                    if !tools.isEmpty {
                        Section(group.0) {
                            ForEach(tools, id: \.self) { kind in
                                let available = game.city.availableTools.contains(kind)
                                Button {
                                    game.choose(.build(kind))
                                } label: {
                                    HStack(spacing: 9) {
                                        TileIcon(
                                            kind: kind, tileSet: game.tileSetChoice,
                                            constructionTechnology: game.city.technology.level
                                        )
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(kind.title).fontWeight(.medium)
                                            Text(
                                                "\(kind.rules.side)×\(kind.rules.side)   ·   \(kind.price(at:game.city.technology.level).formatted())"
                                            )
                                            .font(.caption).foregroundStyle(.secondary)
                                            if !available {
                                                Label(
                                                    "Tech \((kind.rules.unlock * 1000).formatted())",
                                                    systemImage: "lock.fill"
                                                ).font(.caption2)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }.padding(5).contentShape(Rectangle())
                                        .background(
                                            game.tool == .build(kind)
                                                ? Color.accentColor.opacity(0.2) : .clear,
                                            in: .rect(cornerRadius: 7))
                                }.buttonStyle(.plain)
                                    .highPriorityGesture(placementGesture(for: kind), isEnabled: available)
                                    .disabled(!available)
                                    .help(kind.hint).accessibilityLabel(kind.title)
                                    .cityTourTarget(group.0 == BuildingKind.essentials.title && kind == .farm
                                        ? .construction : nil)
                                    .accessibilityValue(
                                        available
                                            ? "\(kind.price(at:game.city.technology.level))"
                                            : "Locked until technology \(kind.rules.unlock*1000)")
                            }
                        }
                    }
                }
            }.listStyle(.sidebar).padding(.horizontal, -12)
            if case .build(let kind) = game.tool {
                Text(kind.hint).font(.callout).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true
                ).padding(.bottom, 10)
            }
        }.padding(.horizontal, 12).background(.bar)
            .onChange(of: dragging) { _, active in
                if !active {
                    game.drag = nil
                    game.dragCancelled = false
                }
            }
    }
}

struct MapControls: View {
    let game: Game
    var quote: String? {
        if let selection = game.demolitionPreview {
            return "Bulldoze · \(selection.sites.count.formatted()) sites · \(selection.cost.formatted())"
        }
        guard let p = game.previewPosition else { return nil }
        do {
            switch game.previewTool {
            case .inspect: return nil
            case .build(let kind):
                return "\(kind.title) · \(try game.city.preview(kind,at:p).cost.formatted())"
            case .demolish: return "Bulldoze · \(try game.city.previewDemolition(at:p).cost.formatted())"
            }
        } catch { return error.reason }
    }
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button("Zoom Out", systemImage: "minus") { game.camera.zoom(0.8) }
                Button("Fit City", systemImage: "arrow.up.left.and.arrow.down.right") { game.camera.zoom(0) }
                Button("Zoom In", systemImage: "plus") { game.camera.zoom(1.25) }
                Spacer()
                if !game.right { LayerPicker(game: game).frame(width: 142) }
            }.labelStyle(.iconOnly)
            if let route = game.city.routePreview {
                VStack {
                    Text(
                        "\(route.segments.count) cells · \(route.reused) reused · \(route.replacements) replaced · \(route.cost.formatted()) total"
                    )
                    if let error = route.obstruction { Text(error.reason).foregroundStyle(.orange) }
                    HStack {
                        Button("Cancel") { game.cancelRoute() }
                        Button("Build selection") { game.confirm() }.disabled(!route.canConfirm)
                    }
                }
            } else if game.previewTool != .inspect {
                HStack {
                    Text(quote ?? "Select a site on the map").font(.callout)
                    Spacer()
                    Button("Cancel") { game.choose(.inspect) }
                }
            }
            if game.layer == .transitCapacity { TransitCapacityPicker(game: game) }
            if game.layer != .normal && !game.legendHidden {
                HStack(alignment: .top) {
                    Text(game.layer.legend).font(.caption)
                    Button("Close legend", systemImage: "xmark.circle.fill") { game.legendHidden = true }
                        .labelStyle(.iconOnly).buttonStyle(.plain)
                }
            }
        }.padding(9).background(.regularMaterial, in: .rect(cornerRadius: 14)).contentShape(Rectangle())
            .onTapGesture {}
    }
}

struct Playback: View {
    let game: Game
    var body: some View {
        VStack(spacing: 8) {
            if game.logExpanded {
                ScrollView {
                    LazyVStack(alignment: .leading) {
                        ForEach(game.log.reversed()) { item in
                            Button {
                                if let p = item.point {
                                    game.jumpTo(p)
                                    game.logExpanded = false
                                }
                            } label: {
                                Text("\(item.day.cityDate)   \(item.text) \(item.point == nil ? "" : "↗")")
                            }.buttonStyle(.plain)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 150)
                Divider()
            }
            HStack {
                let clock = game.city.clock
                Button(
                    clock.isPaused ? "Resume" : "Pause",
                    systemImage: clock.isPaused ? "play.fill" : "pause.fill"
                ) { game.togglePause() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!game.acceptsMapKeys || game.city.routePreview != nil)
                Picker("Speed", selection: Binding(get: { clock.speed }, set: game.speed)) {
                    ForEach(SimulationClock.Speed.allCases, id: \.self) { speed in
                        Text(clock.speedMultiplierLabel(for: speed)).tag(speed)
                    }
                }.pickerStyle(.segmented).labelsHidden().disabled(game.city.routePreview != nil)
                if clock.isPaused { Text("Paused").font(.caption.bold()).foregroundStyle(.orange) }
            }
            Button {
                game.logExpanded.toggle()
            } label: {
                HStack {
                    Image(systemName: "list.bullet")
                    Text(game.log.last?.text ?? "Event log").lineLimit(1)
                    Spacer()
                    Image(systemName: game.logExpanded ? "chevron.down" : "chevron.up")
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Event log")
        }.padding(12).frame(maxWidth: 470).background(.regularMaterial, in: .rect(cornerRadius: 17)).shadow(
            color: .black.opacity(0.2), radius: 8
        ).contentShape(Rectangle()).onTapGesture {}
    }
}
