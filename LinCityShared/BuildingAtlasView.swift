import CitySimulation
import SwiftUI

struct BuildingAtlasView: View {
    let game: Game
    private let close: () -> Void
    @State private var selection: HelpPage
    @State private var history: [HelpPage] = []

    init(game: Game, start: HelpPage = .topic(.welcome), close: (() -> Void)? = nil) {
        self.game = game
        self.close = close ?? { game.dismiss() }
        _selection = State(initialValue: start)
    }

    private func visit(_ page: HelpPage) {
        guard page != selection else { return }
        history.append(selection)
        selection = page
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("LinCity Rebuilt Help", systemImage: "book")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                #if os(iOS)
                    Button("Building Atlas", systemImage: "books.vertical") {
                        visit(.building(.residenceLL))
                    }
                    .accessibilityIdentifier("help.atlas")
                #endif
                Button("Back", systemImage: "arrow.uturn.backward") {
                    if let last = history.popLast() { selection = last }
                }
                .disabled(history.isEmpty)
                .accessibilityIdentifier("help.back")
                Button("Done", action: close)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Close Help")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            GeometryReader { geometry in
                if geometry.size.width >= 640 {
                    HStack(spacing: 0) {
                        index.frame(width: 224)
                        Divider()
                        detail
                    }
                } else {
                    VStack(spacing: 0) {
                        Picker("Contents", selection: Binding(get: { selection }, set: visit)) {
                            ForEach(HelpPage.sections, id: \.title) { group in
                                Section(group.title) {
                                    ForEach(group.pages, id: \.self) { page in
                                        Text(page.title).tag(page)
                                    }
                                }
                            }
                        }
                        .pickerStyle(.menu)
                        .padding(8)
                        Divider()
                        detail
                    }
                }
            }
        }
        .background(.background)
    }

    private var index: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(HelpPage.sections, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.pages, id: \.self) { page in
                            Button { visit(page) } label: {
                                HStack(spacing: 10) {
                                    if case .building(let kind) = page {
                                        TileIcon(kind: kind, tileSet: game.tileSetChoice)
                                    }
                                    Text(page.title).multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 6).padding(.vertical, 5)
                                .background(selection == page ? Color.accentColor.opacity(0.17) : .clear,
                                            in: .rect(cornerRadius: 8))
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selection == page ? .isSelected : [])
                            .accessibilityIdentifier("atlas.entry." + page.identifier)
                            .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
                            .listRowSeparator(.hidden)
                            .id(page)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .accessibilityLabel("Help contents")
            .onChange(of: selection, initial: true) { _, page in
                proxy.scrollTo(page, anchor: .center)
            }
        }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(selection.title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("atlas.page.title")
                    switch selection {
                    case .building(let kind):
                        BuildingAtlasDetail(kind: kind, technology: game.city.technology.level,
                                            tiles: try? Tiles.forChoice(game.tileSetChoice).get())
                    case .topic(let topic):
                        let article = topic.article
                        Text(article.introduction).font(.title3).foregroundStyle(.secondary)
                        ForEach(article.sections, id: \.heading) { section in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(section.heading).font(.headline).accessibilityAddTraits(.isHeader)
                                Text(section.text)
                            }
                        }
                    }
                    if selection == .topic(.licensing) {
                        if let sourceURL = URL(string: "https://github.com/jimstudt/lincity-rebuilt") {
                            Link("LinCity Rebuilt source on GitHub", destination: sourceURL)
                                .accessibilityIdentifier("help.source.github")
                        }
                        if let archiveURL = URL(string: "https://github.com/jimstudt/lincity-rebuilt/releases/download/original-lincity-1.12.0/lincity-1.12.0.tar.gz") {
                            Link("Download original LinCity 1.12.0 source (.tar.gz)", destination: archiveURL)
                                .accessibilityIdentifier("help.source.original")
                        }
                    }
                    HelpMaps(page: selection, choice: game.tileSetChoice)
                    Divider()
                    Text("See also").font(.headline).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], spacing: 8) {
                        ForEach(selection.related, id: \.self) { destination in
                            Button { visit(destination) } label: {
                                Text(destination.title).frame(maxWidth: .infinity, minHeight: 28)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("help.link." + destination.identifier)
                        }
                    }
                }
                .frame(maxWidth: 870, alignment: .leading)
                .padding(22)
                .frame(maxWidth: .infinity)
            }
            .id(selection)
            .accessibilityIdentifier("help.article")
            Divider()
            HStack {
                let previous = selection.neighbor(-1)
                let next = selection.neighbor(1)
                Button("Prev", systemImage: "chevron.left") {
                    if let previous { visit(previous) }
                }.disabled(previous == nil).accessibilityIdentifier("help.prev")
                Spacer()
                if let i = HelpPage.order.firstIndex(of: selection) {
                    Text("\(i + 1) of \(HelpPage.order.count)").monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    if let next { visit(next) }
                } label: {
                    HStack { Text("Next"); Image(systemName: "chevron.right") }
                }.disabled(next == nil).accessibilityIdentifier("help.next")
            }
            .buttonStyle(.bordered)
            .padding(.horizontal, 18).padding(.vertical, 10)
        }
    }
}

private struct BuildingAtlasDetail: View {
    let kind: BuildingKind
    let technology: Int
    let tiles: (any TileSet)?

    var body: some View {
        let entry = BuildingAtlasEntry.details(for: kind)
        VStack(alignment: .leading, spacing: 18) {
            Text(entry.description).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    AtlasSite(kind: kind, tiles: tiles)
                    facts(entry).frame(minWidth: 240, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 16) {
                    AtlasSite(kind: kind, tiles: tiles)
                    facts(entry)
                }
            }

            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Operating notes").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                ForEach(kind.operatingNotes, id: \.self) { note in
                    Text(note).fixedSize(horizontal: false, vertical: true)
                }
            }

            if !kind.helpExamples.isEmpty, let tiles {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], alignment: .leading, spacing: 12) {
                    ForEach(kind.helpExamples, id: \.tile) { example in
                        if let image = tiles[example.tile]?.image {
                            VStack(spacing: 5) {
                                Image(decorative: image, scale: 1).interpolation(.none).resizable()
                                    .frame(width: 64, height: 64)
                                Text(example.caption).font(.caption).multilineTextAlignment(.center)
                            }
                        }
                    }
                }
            }

            if kind.isResidence {
                Divider()
                Text("Housing types").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text("Birth rates describe each home as a whole. An occupied, fed and employed home gets one chance of a birth each day. A large HH and a small ML start with the same chance. Health coverage, crowding and access to goods with extra power can lower it.")
                    .foregroundStyle(.secondary)
                Text("Each home also has a daily chance of a death. The ratings compare well-fed homes at their own crowding thresholds with no pollution. Within each type, risk rises with occupancy. Starvation and pollution can also cause deaths. Health care reduces pollution deaths.")
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 172), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(BuildingAtlasCatalog.homes, id: \.self) { home in
                        housingCard(home)
                    }
                }
            }
        }
    }

    private func facts(_ entry: BuildingAtlasEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                fact("Footprint", "\(kind.rules.side) × \(kind.rules.side) cells")
                if !kind.isResidence {
                    fact("Technology", kind.rules.unlock == 0 ? "Available from the start" : (kind.rules.unlock * 1_000).formatted())
                    fact("Build price", kind.price(at: technology).formatted())
                    if kind.price(at: technology) != kind.rules.base {
                        fact("Base price", kind.rules.base.formatted())
                    }
                }
                fact("Bulldoze", kind.canBeBulldozed ? kind.rules.demolition.formatted() : "Unavailable")
            }
            if kind.requiresCredit {
                Text("Requires a nonnegative treasury balance.").font(.callout).foregroundStyle(.secondary)
            }
            LabeledContent("Consumes", value: entry.consumes)
            LabeledContent("Produces", value: entry.produces)
            if let cargo = entry.cargo {
                LabeledContent("Gold cargo connections", value: cargo)
            }
            if let upkeep = entry.upkeep {
                LabeledContent("Upkeep", value: upkeep)
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 12))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).fontWeight(.medium)
        }
    }

    private func housingCard(_ home: BuildingKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let image = tiles?[home.tile]?.image {
                    Image(decorative: image, scale: 1)
                        .resizable().interpolation(.none)
                        .frame(width: 40, height: 40)
                        .clipShape(.rect(cornerRadius: 5))
                }
                Text(home.title).font(.headline)
            }
            if home.rules.unlock == 0 {
                Text("Available from the start").foregroundStyle(.secondary)
            } else {
                Text("Requires \((home.rules.unlock * 1_000).formatted()) technology")
                    .foregroundStyle(.secondary)
            }
            if let limit = home.residenceLimit {
                Text("Crowding above \(limit) residents")
            }
            if let rates = home.atlasRates {
                Text("Birth rate · \(rates.birth)")
                Text("Natural death rate · \(rates.death)")
            }
            Text("Build price \(home.price(at: technology).formatted())")
            if home.price(at: technology) != home.rules.base {
                Text("Base price \(home.rules.base.formatted())").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
    }
}

struct ContactSupportButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Contact Support…", systemImage: "questionmark.bubble") {
            openURL(URL(string: "https://lincity-rebuilt.lunarware.com/support/")!)
        }
    }
}
