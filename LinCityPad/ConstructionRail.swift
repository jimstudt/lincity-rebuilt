import CitySimulation
import SwiftUI

struct ConstructionRail: View {
    let game: Game
    let placement: PadPlacement
    @State private var expanded: String?
    @State private var anchors: [String: CGRect] = [:]
    @State private var highlighted: BuildingKind?
    @State private var dragging: BuildingKind?
    @State private var dragCancelled = false
    @State private var categoryTouch = false
    @State private var wasOpen = false
    @GestureState private var tracking = false

    private let slideWidth: CGFloat = 96
    private let slideRowHeight: CGFloat = 58
    private let detailWidth: CGFloat = 270
    private let detailRowHeight: CGFloat = 54

    var body: some View {
        GeometryReader { proxy in
            let viewport = proxy.frame(in: .global)
            ZStack(alignment: .leading) {
                if expanded != nil && dragging == nil {
                    Color.clear.ignoresSafeArea().contentShape(Rectangle())
                        .onTapGesture { close() }
                        .accessibilityHidden(true)
                }
                buttons
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                        placement.tools = $0
                    }
                    .padding(.leading, 12)

                if let group = BuildingKind.categories.first(where: { $0.title == expanded }) {
                    let choices = unlocked(group)
                    let rect = paletteRect(for: group.title, count: choices.count, slide: categoryTouch)
                    palette(choices, group: group.title, slide: categoryTouch)
                        .position(x: rect.midX - viewport.minX, y: rect.midY - viewport.minY)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .onChange(of: tracking) { _, active in
            if !active && (categoryTouch || dragging != nil) { cancelGesture() }
        }
        .onChange(of: game.dialog) { _, dialog in
            if dialog != nil { cancelGesture() }
        }
        .onDisappear {
            placement.tools = .zero
            cancelGesture()
        }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button { close(); game.choose(.inspect) } label: {
                toolIcon("pointer.arrow", selected: game.tool == .inspect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Inspect")
            .accessibilityIdentifier("tools.Inspect")
            .accessibilityAddTraits(game.tool == .inspect ? .isSelected : [])
            .cityTourTarget(.inspect)

            Button { close(); game.choose(.demolish) } label: {
                toolIcon("clear", selected: game.tool == .demolish, tint: .red)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bulldoze")
            .accessibilityIdentifier("tools.Bulldoze")
            .accessibilityAddTraits(game.tool == .demolish ? .isSelected : [])
            .cityTourTarget(.bulldoze)

            Capsule().fill(.primary.opacity(0.25)).frame(width: 26, height: 1)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                ForEach(BuildingKind.categories, id: \.title) { group in
                    let selected = game.selectedGroup == group.title && group.kinds.contains { game.tool == .build($0) }
                    toolIcon(group.symbol, selected: selected || expanded == group.title)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                            anchors[group.title] = $0
                        }
                        .gesture(categoryGesture(group))
                        .accessibilityLabel(group.title)
                        .accessibilityIdentifier("tools." + group.title)
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { expanded = expanded == group.title ? nil : group.title }
                }
            }
            .cityTourTarget(.construction)
        }
    }

    private func toolIcon(_ symbol: String, selected: Bool, tint: Color = .accentColor) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .frame(width: 50, height: 50)
            .glassEffect(.regular.tint(selected ? tint.opacity(0.55) : nil).interactive(), in: .circle)
            .contentShape(Circle())
    }

    private func unlocked(_ group: BuildingKind.Group) -> [BuildingKind] {
        group.kinds.filter { game.city.availableTools.contains($0) }
    }

    private func paletteRect(for group: String, count: Int, slide: Bool) -> CGRect {
        let anchor = anchors[group] ?? placement.tools
        let bounds = placement.map
        let height = CGFloat(max(1, count)) * (slide ? slideRowHeight : detailRowHeight)
        return CGRect(x: anchor.maxX + 8,
                      y: min(max(anchor.midY - height / 2, bounds.minY + 8), bounds.maxY - height - 8),
                      width: slide ? slideWidth : detailWidth, height: height)
    }

    private func palette(_ choices: [BuildingKind], group: String, slide: Bool) -> some View {
        VStack(spacing: 0) {
            if choices.isEmpty {
                Image(systemName: "lock")
                    .frame(width: slide ? slideWidth : detailWidth,
                           height: slide ? slideRowHeight : detailRowHeight)
                    .accessibilityLabel("No unlocked buildings in this category")
            }
            ForEach(choices, id: \.self) { kind in
                Button { if dragging == nil { select(kind, group: group) } } label: {
                    tileLabel(kind, slide: slide)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(tileDrag(kind, group: group), isEnabled: !slide)
                .accessibilityLabel(kind.title)
                .accessibilityValue(slide ? "" : buildingDetails(kind))
                .accessibilityIdentifier("build." + kind.rawValue)
                .accessibilityHint(kind.hint)
            }
        }
        .opacity(dragging == nil ? 1 : 0)
        .glassEffect(dragging == nil ? .regular : .identity, in: .rect(cornerRadius: 16))
        .accessibilityHidden(dragging != nil)
        .accessibilityAction(.escape) { close() }
    }

    private func buildingDetails(_ kind: BuildingKind) -> String {
        let side = kind.rules.side
        let cost = kind.price(at: game.city.technology.level)
        return "\(side)×\(side)  ·  \(cost.formatted())"
    }

    private func tileLabel(_ kind: BuildingKind, slide: Bool) -> some View {
        HStack(spacing: 10) {
            TileIcon(kind: kind, tileSet: game.tileSetChoice,
                     constructionTechnology: game.city.technology.level)
            if !slide {
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title).font(.subheadline.weight(.medium))
                    Text(buildingDetails(kind)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .frame(width: slide ? slideWidth : detailWidth,
               height: slide ? slideRowHeight - 8 : detailRowHeight)
        .background(highlighted == kind || game.tool == .build(kind)
                    ? Color.accentColor.opacity(0.4) : .clear, in: .rect(cornerRadius: 10))
        .padding(.vertical, slide ? 4 : 0)
        .contentShape(Rectangle())
    }

    private func slideChoice(at point: CGPoint, in rect: CGRect, choices: [BuildingKind]) -> BuildingKind? {
        guard rect.contains(point) else { return nil }
        let offset = point.y - rect.minY
        let row = Int(offset / slideRowHeight)
        let withinRow = offset - CGFloat(row) * slideRowHeight
        guard choices.indices.contains(row), withinRow >= 4, withinRow < slideRowHeight - 4 else { return nil }
        return choices[row]
    }

    private func categoryGesture(_ group: BuildingKind.Group) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($tracking) { _, active, _ in active = true }
            .onChanged { value in
                if !categoryTouch {
                    categoryTouch = true
                    wasOpen = expanded == group.title
                    expanded = group.title
                }
                let choices = unlocked(group)
                let rect = paletteRect(for: group.title, count: choices.count, slide: true)
                if let dragging {
                    updateDrag(dragging, at: value.location)
                } else if let choice = slideChoice(at: value.location, in: rect, choices: choices) {
                    highlighted = choice
                } else if value.location.x > rect.maxX, let highlighted,
                          let row = choices.firstIndex(of: highlighted),
                          abs(value.location.y - (rect.minY + (CGFloat(row) + 0.5) * slideRowHeight))
                            <= slideRowHeight / 2 {
                    beginDrag(highlighted, group: group.title, at: value.location)
                } else if !rect.contains(value.location) {
                    highlighted = nil
                }
            }
            .onEnded { value in
                categoryTouch = false
                let choices = unlocked(group)
                let rect = paletteRect(for: group.title, count: choices.count, slide: true)
                if dragging != nil { finishDrag(at: value.location) }
                else if let choice = slideChoice(at: value.location, in: rect, choices: choices)
                            ?? (rect.contains(value.location) ? highlighted : nil) {
                    select(choice, group: group.title)
                } else if abs(value.translation.width) < 8 && abs(value.translation.height) < 8 {
                    if wasOpen { close() }
                } else { close() }
            }
    }

    private func tileDrag(_ kind: BuildingKind, group: String) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($tracking) { _, active, _ in active = true }
            .onChanged { value in
                if dragging == nil && value.translation.width > abs(value.translation.height) {
                    // Dragging a detailed row may begin before leaving the wider list.
                    beginDrag(kind, group: group, at: value.location)
                } else if dragging == kind {
                    updateDrag(kind, at: value.location)
                }
            }
            .onEnded { value in
                if dragging == kind { finishDrag(at: value.location) }
            }
    }

    private func select(_ kind: BuildingKind, group: String) {
        game.selectedGroup = group
        game.choose(.build(kind))
        close()
    }

    private func beginDrag(_ kind: BuildingKind, group: String, at point: CGPoint) {
        dragging = kind
        game.selectedGroup = group
        game.choose(.build(kind))
        updateDrag(kind, at: point)
    }

    private func updateDrag(_ kind: BuildingKind, at point: CGPoint) {
        guard !dragCancelled else { return }
        if placement.isAtScreenEdge(point) {
            // Keep the source gesture alive until lift, so moving back in cannot restart it.
            dragCancelled = true
            placement.cancel(game)
            game.choose(.inspect)
        } else {
            placement.move(kind, to: point, game: game)
        }
    }

    private func finishDrag(at point: CGPoint) {
        guard let dragging else { return }
        updateDrag(dragging, at: point)
        if !dragCancelled { placement.finish(dragging, at: point, game: game) }
        if game.tool == .build(dragging), game.city.routePreview == nil { game.choose(.inspect) }
        close()
    }

    private func cancelGesture() {
        if let dragging {
            placement.cancel(game)
            if game.tool == .build(dragging) { game.choose(.inspect) }
        }
        close()
    }

    private func close() {
        expanded = nil
        highlighted = nil
        dragging = nil
        dragCancelled = false
        categoryTouch = false
    }
}
