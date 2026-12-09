public struct RoutePreview: Equatable, Sendable {
    public struct Segment: Equatable, Sendable {
        public let position: Position
        public let previous: BuildingKind?
    }

    public let kind: BuildingKind
    public let requested: [Position]
    public let overwrite: Bool
    public let segments: [Segment]
    public let obstruction: ConstructionError?
    public let cost: Int

    public var canConfirm: Bool { !segments.isEmpty }
    public var reused: Int { segments.count { $0.previous == kind } }
    public var replacements: Int { segments.count { $0.previous != nil && $0.previous != kind } }
    public var blockedPosition: Position? { obstruction == nil ? nil : requested[segments.count] }
}

extension Simulation {
    /// An adjustment replaces the pending quote without adding another pause.
    @discardableResult
    public mutating func planRoute(
        _ kind: BuildingKind, along path: [Position], overwrite: Bool = false
    ) throws(ConstructionError) -> RoutePreview {
        guard kind.supportsDragRoute, let start = path.first else { throw .invalidRoute }
        guard kind.isTransport || path.allSatisfy({ $0.x == start.x }) || path.allSatisfy({ $0.y == start.y })
        else { throw .invalidRoute }
        let quote = quoteRoute(kind, along: path, overwrite: kind.isTransport && overwrite)
        if routePreview == nil { clock.suspend(for: .routePlanning) }
        routePreview = quote
        return quote
    }

    public mutating func cancelRoute() {
        guard routePreview != nil else { return }
        routePreview = nil
        clock.endSuspension(for: .routePlanning)
    }

    /// Revalidate the entire prefix before changing even its first cell.
    public mutating func confirmRoute() throws(ConstructionError) {
        guard let pending = routePreview else { throw .invalidRoute }
        let current = quoteRoute(pending.kind, along: pending.requested, overwrite: pending.overwrite)
        guard current == pending else {
            routePreview = current
            throw .previewChanged
        }
        guard current.canConfirm else { throw current.obstruction ?? .invalidRoute }

        for segment in current.segments where segment.previous != current.kind {
            if let old = world.buildings[segment.position] { world.remove(old) }
            world.install(Building(current.kind, at: segment.position, technology: technology.level))
        }
        treasury -= current.cost
        if current.kind == .powerLine || !power.grids.isEmpty { power.remap(in: world) }
        cancelRoute()
    }

    private func quoteRoute(_ kind: BuildingKind, along path: [Position], overwrite: Bool) -> RoutePreview {
        var segments: [RoutePreview.Segment] = []
        var visited: Set<Position> = []
        var cost = 0
        var obstruction: ConstructionError?
        for point in path {
            if let last = segments.last, !last.position.neighbors.contains(point) {
                obstruction = .invalidRoute
                break
            }
            if !visited.insert(point).inserted {
                segments.append(.init(position: point, previous: kind))
                continue
            }
            let previous = world.building(at: point)?.kind
            if kind.requiresCredit, previous != kind, treasury < cost {
                obstruction = .creditRequired
                break
            }
            do {
                cost += try preview(kind, at: point).cost
            } catch {
                if case .occupied = error, previous == kind {
                    // A straight drag can continue through a matching existing tile.
                } else if case .occupied = error, kind.isTransport, overwrite, let previous, previous.isTransport {
                    cost += previous.rules.demolition + kind.price(at: technology.level)
                } else {
                    obstruction = error
                    break
                }
            }
            segments.append(.init(position: point, previous: previous))
        }
        return RoutePreview(
            kind: kind, requested: path, overwrite: overwrite, segments: segments,
            obstruction: obstruction, cost: cost
        )
    }
}
