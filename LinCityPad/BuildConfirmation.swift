import CitySimulation
import SwiftUI

struct BuildConfirmation: View {
    @Bindable var game: Game

    var body: some View {
        HStack(spacing: 12) {
            Button("Cancel", systemImage: "xmark") { game.choose(.inspect) }
                .labelStyle(.iconOnly).frame(width: 44, height: 44)
            if case .build(let kind) = game.tool, kind.isTransport {
                Toggle("Replace transport", isOn: $game.overwrite)
                    .fixedSize()
                    .onChange(of: game.overwrite) { _, _ in
                        if let route = game.city.routePreview { game.plan(route.requested) }
                    }
            }
            if let route = game.city.routePreview {
                VStack(alignment: .leading) {
                    Text(
                        "\(route.segments.count) cells · \(route.reused) reused · \(route.replacements) replaced"
                    )
                    if let reason = route.obstruction { Text(reason.reason).foregroundStyle(.red) }
                }
                Button("Build · \(route.cost.formatted())") { game.confirm() }
                    .buttonStyle(.borderedProminent).disabled(!route.canConfirm)
            } else if let selection = game.demolitionPreview {
                Text("Bulldoze selection · \(selection.sites.count.formatted()) sites · \(selection.cost.formatted())")
            } else if let point = game.hover {
                confirmation(at: point)
            } else {
                switch game.tool {
                case .inspect: EmptyView()
                case .demolish: Text("Tap a site to review demolition")
                case .build(let kind):
                    if kind.isTransport {
                        Text("Drag a route for \(kind.title)")
                    } else if kind.supportsDragRoute {
                        Text("Drag a straight line for \(kind.title)")
                    } else {
                        Text("Drag to place \(kind.title)")
                    }
                }
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(.leading, 4).padding(.trailing, 16).padding(.vertical, 4)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .contentShape(Rectangle()).onTapGesture {}
    }

    @ViewBuilder private func confirmation(at point: Position) -> some View {
        switch game.tool {
        case .inspect: EmptyView()
        case .build(let kind):
            switch Result(catching: { () throws(ConstructionError) -> Placement in
                try game.city.preview(kind, at: point)
            }) {
            case .success(let quote):
                Text(kind.title)
                Text("Release to build · \(quote.cost.formatted())")
            case .failure(let error): Text(error.reason).foregroundStyle(.red)
            }
        case .demolish:
            switch Result(catching: { () throws(ConstructionError) -> Demolition in
                try game.city.previewDemolition(at: point)
            }) {
            case .success(let plan):
                Text("Removal · \(plan.cost.formatted())")
                Button("Bulldoze", role: .destructive) {
                    game.demolish(point)
                    game.hover = nil
                }.buttonStyle(.borderedProminent)
            case .failure(let error): Text(error.reason).foregroundStyle(.red)
            }
        }
    }
}
