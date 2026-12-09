import CitySimulation
import CityStorage
import SwiftUI

struct GameSheet: View {
    @Bindable var game: Game
    let dialog: Dialog
    @State private var name = ""
    @State private var village = true
    #if os(macOS)
        @Environment(\.openWindow) private var openWindow
    #else
        @State private var showHelp = false
    #endif

    private var tradeHelp: HelpPage {
        let port = game.actionSite.flatMap { game.city.world.building(at: $0) }?.kind == .port
        return port ? .building(.port) : .topic(.marketTrade)
    }

    @State private var choice: CityRevision?

    var title: String {
        switch dialog {
        case .reports: "City Report"
        case .buildingAtlas: "Building Atlas"
        case .new: "New City"
        case .save: "Save City"
        case .library: "Saved Cities"
        case .trade: "Trade settings"
        case .survey: "Survey coal deposits?"
        case .remove: game.removalCount == 1 ? "Bulldoze this site?" : "Bulldoze \(game.removalCount.formatted()) sites?"
        case .launch: "Launch this rocket?"
        case .quoteChanged: "The quote changed drastically"
        case .help: "Playing LinCity Rebuilt"
        case .classicTiles: "Download Classic tiles?"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Label("Paused", systemImage: "pause.fill").foregroundStyle(.secondary)
            }
            #if os(iOS)
                if dialog == .classicTiles {
                    content
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) { content }.frame(
                            maxWidth: .infinity, alignment: .leading)
                    }
                    .textFieldStyle(.roundedBorder)
                }
            #else
                content
            #endif
            if let message = game.message { Text(message).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                if dialog == .trade {
                    Button("Help") {
                        #if os(macOS)
                            game.openHelp(tradeHelp, using: openWindow)
                        #else
                            showHelp = true
                        #endif
                    }
                    .accessibilityIdentifier("trade.help")
                }
                Spacer()
                if choice == nil {
                    Button([.trade, .help, .library, .quoteChanged].contains(dialog) ? "Done" : "Cancel",
                        role: dialog == .classicTiles ? .cancel : nil
                    ) {
                        game.dismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("gameSheet.dismiss")
                }
                switch dialog {
                case .new:
                    Button("Start City") {
                        var city = Simulation(
                            seed: .random(in: .min ... .max), start: village ? .village : .bareBoard)
                        city.clock.pause()
                        game.replace(with: CitySession(name: name, city: city))
                    }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                case .save:
                    Button("Save") { Task { await game.save(name: name) } }
                        .keyboardShortcut(.defaultAction).disabled(game.library == nil)
                case .launch, .survey:
                    Button(dialog == .launch ? "Launch" : "Survey") { game.acceptDialog() }
                case .remove:
                    Button("Bulldoze", role: .destructive) { game.acceptDialog() }
                        .accessibilityIdentifier("demolition.confirm")
                case .classicTiles:
                    Button("Download") { game.downloadClassicTiles() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(game.isDownloadingClassicTiles)
                        .accessibilityIdentifier("classicTiles.download")
                default: EmptyView()
                }
            }
        }.padding(24)
            #if os(macOS)
                .frame(width: dialog == .library ? 620 : 470)
            #endif
            .disabled(game.working)
            .onAppear { name = dialog == .new ? "New City" : game.session.name }
            #if os(iOS)
            .sheet(isPresented: $showHelp) {
                BuildingAtlasView(game: game, start: tradeHelp) {
                    showHelp = false
                }
                    .onAppear { game.city.clock.suspend(for: .blockingDialog) }
                    .onDisappear { game.city.clock.endSuspension(for: .blockingDialog) }
            }
            #endif
    }

    @ViewBuilder var content: some View {
        switch dialog {
        case .reports, .buildingAtlas, .help: EmptyView()
        case .new:
            TextField("City name", text: $name)
            Picker("Starting map", selection: $village) {
                Text("Random village").tag(true)
                Text("Bare board").tag(false)
            }.pickerStyle(.segmented)
            Text("Starting a city replaces your open session. Save any progress you want to keep first.")
        case .save:
            TextField("City name", text: $name)
            Text("Choose a different name to create a separate save point. Your current session resumes automatically on this device.")
            Text(
                game.status?.isLocalOnly == true
                    ? "Stored on this device. Older versions remain in Saved Cities."
                    : "Save locally first, then sync with iCloud.")
        case .library: library
        case .quoteChanged: EmptyView()
        case .classicTiles:
            if game.isDownloadingClassicTiles {
                ProgressView("Downloading and installing Classic tiles…")
            } else {
                Text("Download the original LinCity 1.12.0 artwork (about 1.2 MB). Once installed, Classic tiles are available offline.")
            }
        case .survey:
            Text("Survey the entire map for coal deposits and unlock the Coal layer. The one-time fee is 1,000,000 credits.")
            if game.city.treasury < 1_000_000 {
                Text("This will put the city in debt.").foregroundStyle(.secondary)
            }
        case .remove:
            Text("Bulldozing costs \(game.removalFee.formatted()) credits.").font(.headline)
            if let site = game.actionSite {
                if case .shanty = game.city.world.cell(at: site)?.terrain {
                    Text("Removing the shanty starts a fire.")
                } else if game.city.world.building(at: site)?.kind.isResidence == true {
                    Text("Residents return to the unhoused population.")
                }
            }
        case .launch:
            Text("A failed launch can start fires. Successful evacuation flights carry up to 1,000 people.")
        case .trade:
            if let p = game.actionSite, let b = game.city.world.building(at: p) {
                if b.kind == .market {
                    Text("Exchange with transport").font(.headline)
                    ForEach(Commodity.marketOptions, id: \.self) { resource in
                        Toggle(resource.rawValue.capitalized, isOn: trade(.exchange, resource, p))
                    }
                    Text("Waste moves automatically. Nearby buildings can still trade directly.")
                } else if b.kind == .port {
                    ForEach(Commodity.portOptions, id: \.self) { resource in
                        HStack {
                            Text(resource.rawValue.capitalized)
                            Spacer()
                            Toggle("Import", isOn: trade(.importing, resource, p))
                            Toggle("Export", isOn: trade(.exporting, resource, p))
                        }
                    }
                }
            }

        }
    }

    func trade(_ setting: TradeSetting, _ resource: Commodity, _ point: Position) -> Binding<Bool> {
        Binding(
            get: {
                guard let b = game.city.world.building(at: point) else { return false }
                switch setting {
                case .exchange: return b.exchange.contains(resource)
                case .importing: return b.imports.contains(resource)
                case .exporting: return b.exports.contains(resource)
                }
            }, set: { enabled in _ = game.city.setTrade(setting, for: resource, enabled: enabled, at: point) }
        )
    }

    @ViewBuilder var library: some View {
        if let status = game.status {
            if let error = status.syncError { Text(error).foregroundStyle(.orange) }
            if let warning = status.localWarnings.first { Text(warning).foregroundStyle(.orange) }
            if let choice {
                Text("Keep your progress in “\(game.session.name)” before opening “\(choice.name)”?")
                    .font(.headline)
                Text("Discarding progress leaves the named saves unchanged.")
                HStack {
                    Button("Cancel") { game.dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Discard Progress", role: .destructive) { Task { await game.open(choice.id) } }
                    Button(game.session.revision == nil ? "Save and Open" : "Update Save and Open") {
                        Task { await game.save(name: game.session.name, thenOpen: choice.id) }
                    }
                }
            } else if status.current.isEmpty {
                ContentUnavailableView(
                    "No saved cities", systemImage: "folder",
                    description: Text("Use File → Save City to save your first city."))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(status.current.keys.sorted(by: { $0.uuidString < $1.uuidString }), id: \.self)
                        { id in
                            let versions = status.current[id, default: []]
                            if versions.count > 1 {
                                Text("Conflicting versions · choose one or decide later").font(.headline)
                            }
                            ForEach(versions) { version in
                                revisionRow(version, status)
                                if let other = versions.first(where: { $0.id != version.id }) {
                                    HStack {
                                        Button("Continue this version") {
                                            resolve(version, other, copy: false)
                                        }
                                        Button("Keep both cities") { resolve(version, other, copy: true) }
                                    }
                                }
                            }
                            DisclosureGroup("Earlier versions") {
                                ForEach(game.history.filter { $0.cityID == id && !versions.contains($0) }) {
                                    previous in
                                    revisionRow(previous, status)
                                }
                            }
                            Divider()
                        }
                    }
                }.frame(height: 330)
                    .task(
                        id: status.current.values.flatMap { $0 }.map(\.id).sorted {
                            $0.uuidString < $1.uuidString
                        }
                    ) {
                        guard let store = game.library else { return }
                        var revisions = [CityRevision]()
                        for id in status.current.keys { revisions += await store.history(of: id) }
                        game.history = revisions
                    }
            }
        } else {
            Text("The city library is unavailable. \(game.log.last?.text ?? "")")
        }
    }

    func revisionRow(_ r: CityRevision, _ state: LibraryState) -> some View {
        let label =
            switch state.status(of: r) {
            case .localOnly: "On this device"
            case .pending: "Pending"
            case .synchronized: "Synced"
            case .needsAttention: "Sync failed"
            }
        return HStack {
            VStack(alignment: .leading) {
                Text(r.name).font(.headline)
                Text("\(r.day.cityDate) · \(r.device) · \(r.savedAt.formatted())").font(.caption)
            }
            Spacer()
            Text(label).foregroundStyle(.secondary)
            Button("Open") {
                if game.hasProgress {
                    choice = r
                } else {
                    Task { await game.open(r.id) }
                }
            }
        }
    }

    func resolve(_ version: CityRevision, _ other: CityRevision, copy: Bool) {
        Task {
            guard let store = game.library else { return }
            do {
                _ = try await store.resolve(
                    continuing: version.id, other: other.id, keepingOtherAs: copy ? other.name + " Copy" : nil
                )
                game.message = "Saved. The original versions remain under Earlier versions."
            } catch { game.message = error.localizedDescription }
        }
    }
}

/// A single acknowledgment covers every event in the same simulation update.
struct CityAnnouncements: ViewModifier {
    let game: Game

    func body(content: Content) -> some View {
        let showing = !game.announcements.isEmpty && game.dialog == nil
        content
            .disabled(showing)
            .accessibilityHidden(showing)
            .overlay {
                if showing {
                    ZStack {
                        Color.black.opacity(0.32).ignoresSafeArea()
                            .contentShape(Rectangle()).onTapGesture {}
                        VStack(alignment: .leading, spacing: 16) {
                            Label("City news", systemImage: "megaphone.fill")
                                .font(.title2.bold())
                                .accessibilityAddTraits(.isHeader)
                            ViewThatFits(in: .vertical) {
                                messages.fixedSize(horizontal: false, vertical: true)
                                ScrollView { messages }
                            }
                            HStack {
                                if let point = game.announcements.first(where: { $0.point != nil })?.point {
                                    Button("Show on Map") {
                                        game.acknowledgeAnnouncements()
                                        game.jumpTo(point)
                                    }
                                }
                                Spacer()
                                Button("OK") { game.acknowledgeAnnouncements() }
                                    .buttonStyle(.borderedProminent)
                                    .keyboardShortcut(.defaultAction)
                                    .accessibilityIdentifier("cityNews.ok")
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: 420, maxHeight: 440, alignment: .center)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
                        .shadow(radius: 20)
                        .padding()
                        .accessibilityAddTraits(.isModal)
                    }
                }
            }
    }

    private var messages: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(game.announcements) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.text).font(.headline)
                    if let detail = entry.detail {
                        Text(detail).foregroundStyle(.secondary)
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
