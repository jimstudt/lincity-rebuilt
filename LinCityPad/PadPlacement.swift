import CitySimulation
import Foundation

/// Both the construction list and the Metal view report touches in window coordinates.
final class PadPlacement {
    var map = CGRect.zero
    var header = CGRect.zero
    var log = CGRect.zero
    var panel = CGRect.zero
    var dashboards: [Dashboard: CGRect] = [:]
    var legend = CGRect.zero
    var tools = CGRect.zero
    var confirmation = CGRect.zero
    private var startingPrice: Int?

    /// Touch input may stop just inside the display when a system edge gesture takes over.
    func isAtScreenEdge(_ point: CGPoint) -> Bool {
        !map.isEmpty && !map.insetBy(dx: 5, dy: 5).contains(point)
    }

    private func localPoint(_ point: CGPoint) -> CGPoint? {
        guard map.contains(point), !header.contains(point), !log.contains(point),
            !legend.contains(point), !dashboards.values.contains(where: { $0.contains(point) }),
            !panel.contains(point), !tools.contains(point), !confirmation.contains(point)
        else { return nil }
        return CGPoint(x: point.x - map.minX, y: point.y - map.minY)
    }

    func move(_ kind: BuildingKind, to point: CGPoint, game: Game) {
        guard game.dialog == nil else {
            cancel(game)
            return
        }
        if !kind.supportsDragRoute && startingPrice == nil {
            startingPrice = kind.price(at: game.city.technology.level)
        }
        guard let local = localPoint(point) else {
            game.hover = nil
            return
        }
        // Keep the entire footprint above the fingertip, with a small gap even at city scale.
        let side = CGFloat(kind.rules.side)
        let size = game.camera.cellSize
        let clearance = max(28, size / 2 + 12)
        let origin = CGPoint(x: local.x - (side - 1) * size / 2, y: local.y - clearance - (side - 0.5) * size)
        let site = game.camera.position(origin)
        if game.hover != site { game.hover = site }
    }

    func finish(_ kind: BuildingKind, at point: CGPoint, game: Game) {
        defer { cancel(game) }
        guard game.tool == .build(kind), game.dialog == nil, localPoint(point) != nil,
            let site = game.hover
        else { return }
        if kind.supportsDragRoute {
            game.planSidebarRoute(kind, at: site)
        } else if let startingPrice {
            game.placeAfterDrag(kind, at: site, startingPrice: startingPrice)
        }
    }

    func cancel(_ game: Game) {
        startingPrice = nil
        game.hover = nil
    }
}
