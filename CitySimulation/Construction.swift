public enum ConstructionError: Error, Equatable, Sendable {
    case outsideInterior(Position)
    case locked(BuildingKind)
    case occupied(Position)
    case creditRequired
    case marketLimit
    case providerLimit
    case missingRiver(Position)
    case formerLandfill(Position)
    case insufficientOre
    case protectedLandfill
    case confirmationRequired
    case fireAlreadyEnded
    case invalidRoute
    case previewChanged
}

public struct Placement: Equatable, Sendable {
    public let kind: BuildingKind
    public let origin: Position
    public let footprint: [Position]
    public let cost: Int
}

extension Simulation {
    public func preview(_ kind: BuildingKind, at origin: Position) throws(ConstructionError) -> Placement {
        guard origin.isBuildable else { throw .outsideInterior(origin) }
        let side = kind.rules.side
        let footprint = origin.square(side: side)
        if let edge = footprint.first(where: { !$0.isBuildable }) { throw .outsideInterior(edge) }
        guard availableTools.contains(kind) else { throw .locked(kind) }
        if kind.requiresCredit && treasury < 0 { throw .creditRequired }
        if kind.isTransport && world.building(at: origin)?.kind == kind {
            return Placement(kind: kind, origin: origin, footprint: footprint, cost: 0)
        }
        if let blocked = footprint.first(where: { !world[$0].isClear }) { throw .occupied(blocked) }
        if kind == .market && world.markets.count >= 512 { throw .marketLimit }
        if kind.isProvider && world.providers.count >= 512 { throw .providerLimit }
        if kind == .port {
            for row in 0..<side {
                let east = origin.offset(side, row)
                guard world[east].terrain == .river else { throw .missingRiver(east) }
            }
        }
        if kind == .oreMine || kind == .landfill {
            if let former = footprint.first(where: { world[$0].wasLandfill }) {
                throw .formerLandfill(former)
            }
            if kind == .oreMine && footprint.reduce(0, { $0 + world[$1].ore }) < 1_000 {
                throw .insufficientOre
            }
        }
        return Placement(
            kind: kind, origin: origin, footprint: footprint, cost: kind.price(at: technology.level))
    }

    @discardableResult
    public mutating func build(_ kind: BuildingKind, at origin: Position) throws(ConstructionError)
        -> Placement
    {
        let placement = try preview(kind, at: origin)
        apply(placement)
        return placement
    }

    public mutating func commit(_ placement: Placement) throws(ConstructionError) {
        let current = try preview(placement.kind, at: placement.origin)
        guard current == placement else { throw .previewChanged }
        apply(current)
    }

    private mutating func apply(_ current: Placement) {
        if current.kind == .water {
            world[current.origin].terrain = .water
            world.connectRivers()
        } else if world[current.origin].owner == nil {
            world.install(Building(current.kind, at: current.origin, technology: technology.level))
        }
        treasury -= current.cost
        if world.buildings[current.origin]?.isGridNode == true || !power.grids.isEmpty {
            power.remap(in: world)
        }
    }

    public mutating func surveyCoal() {
        guard !world.isSurveyed else { return }
        world.isSurveyed = true
        treasury -= 1_000_000
    }
}

public struct Demolition: Equatable, Sendable {
    public let footprint: [Position]
    public let cost: Int
    public var requiresConfirmation: Bool { cost > 1_000 }
}

public struct DemolitionSelection: Equatable, Sendable {
    public let start: Position
    public let end: Position
    public let sites: [Demolition]
    public let cost: Int
    public var requiresConfirmation: Bool { start != end || cost > 1_000 }

    fileprivate let target: DemolitionTarget
}

fileprivate enum DemolitionTarget: Equatable, Sendable {
    case building(BuildingKind)
    case grass, water, river, shanty, fire, burnt

    init(in world: World, at position: Position) {
        if let building = world.building(at: position) {
            self = .building(building.kind)
            return
        }
        self = switch world[position].terrain {
        case .grass: .grass
        case .water: .water
        case .river: .river
        case .shanty: .shanty
        case .fire: .fire
        case .burnt: .burnt
        }
    }
}

extension BuildingKind {
    public var canBeBulldozed: Bool { self != .landfill }
}

extension Simulation {
    public func previewDemolition(at position: Position) throws(ConstructionError) -> Demolition {
        guard position.isBuildable else { throw .outsideInterior(position) }
        if let building = world.building(at: position) {
            guard building.kind.canBeBulldozed else { throw .protectedLandfill }
            return Demolition(footprint: building.footprint, cost: building.kind.rules.demolition)
        }

        let cost: Int
        switch world[position].terrain {
        case .grass: cost = 0
        case .water, .river: cost = BuildingKind.water.rules.demolition
        case .shanty(let origin):
            return Demolition(footprint: origin.square(side: 2), cost: 100_000)
        case .fire(let days) where days >= 5 * Self.daysPerYear: throw .fireAlreadyEnded
        case .fire, .burnt: cost = 1_000
        }
        return Demolition(footprint: [position], cost: cost)
    }

    /// Quote an inclusive rectangle, matching the starting tile's type.
    /// Multi-cell buildings are charged once, even when only a corner lies in the selection.
    public func previewDemolition(from start: Position, through end: Position)
        throws(ConstructionError) -> DemolitionSelection
    {
        let first = try previewDemolition(at: start)
        guard end.isOnMap else { throw .outsideInterior(end) }
        let target = DemolitionTarget(in: world, at: start)
        var sites = [first]
        var seen: Set<Position> = [first.footprint[0]]
        if start != end {
            for y in min(start.y, end.y)...max(start.y, end.y) {
                for x in min(start.x, end.x)...max(start.x, end.x) {
                    let point = Position(x, y)
                    guard point.isBuildable, DemolitionTarget(in: world, at: point) == target,
                        let site = try? previewDemolition(at: point),
                        seen.insert(site.footprint[0]).inserted
                    else { continue }
                    sites.append(site)
                }
            }
        }
        return DemolitionSelection(
            start: start, end: end, sites: sites, cost: sites.reduce(0) { $0 + $1.cost }, target: target)
    }

    public mutating func commit(_ selection: DemolitionSelection, confirmed: Bool = false)
        throws(ConstructionError)
    {
        guard try previewDemolition(from: selection.start, through: selection.end) == selection else {
            throw .previewChanged
        }
        if selection.requiresConfirmation && !confirmed { throw .confirmationRequired }
        for site in selection.sites { applyDemolition(site, at: site.footprint[0]) }
        if !power.grids.isEmpty { power.remap(in: world) }
    }

    @discardableResult
    public mutating func bulldoze(at position: Position, confirmed: Bool = false)
        throws(ConstructionError) -> Demolition
    {
        let plan = try previewDemolition(at: position)
        if plan.requiresConfirmation && !confirmed { throw .confirmationRequired }
        applyDemolition(plan, at: position)
        if !power.grids.isEmpty { power.remap(in: world) }
        return plan
    }

    private mutating func applyDemolition(_ plan: Demolition, at position: Position) {
        if let building = world.building(at: position) {
            populationPool += building.population
            world.remove(building)
        } else {
            switch world[position].terrain {
            case .shanty: ignite(at: position)
            case .fire: world[position].terrain = .burnt
            default: world[position].terrain = .grass
            }
        }
        treasury -= plan.cost
    }
}
