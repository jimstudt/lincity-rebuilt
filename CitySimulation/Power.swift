public enum PowerStatus: Codable, Sendable {
    case deficit, marginal, adequate
}

public enum PowerAccess: Sendable {
    case unavailable, localOnly, industrial
}

extension BuildingKind {
    public static let modernWindmillTechnology = 450_000

    /// The least access that can satisfy this building’s power requests.
    public var minimumPowerAccess: PowerAccess {
        if isResidence { return .localOnly }
        switch self {
        case .farm, .mill: return .localOnly
        case .lightIndustry, .heavyIndustry, .recycling: return .industrial
        default: return .unavailable
        }
    }
}

public struct PowerGrid: Codable, Equatable, Sendable {
    public internal(set) var lines = 0
    public internal(set) var pendingGeneration = 0
    public internal(set) var remaining = 0
    public internal(set) var margin = 0
    public internal(set) var status: PowerStatus = .deficit
    public internal(set) var demand = 0
    public internal(set) var overlayDemand = 0

    mutating func settle() {
        let net = pendingGeneration - lines
        margin = net - demand
        status = margin < 0 ? .deficit : (margin < pendingGeneration / 4 ? .marginal : .adequate)
        remaining = max(0, net)
        pendingGeneration = 0
        demand = 0
        overlayDemand = 0
    }

    mutating func request(_ amount: Int) -> Bool {
        demand += amount
        guard remaining >= amount else { return false }
        remaining -= amount
        return true
    }
}

extension Building {
    var isGridNode: Bool {
        kind == .powerLine || kind.isProvider || kind == .solarPlant || kind == .coalPlant
    }

    public var isLocalWindmill: Bool {
        kind == .windmill && constructionTechnology < BuildingKind.modernWindmillTechnology
    }

    public var ratedOutput: Int {
        let base: Int
        switch kind {
        case .windmill: base = 450
        case .solarPlant: base = 1_800
        case .coalPlant: base = 22_000
        default: return 0
        }
        return base + base * constructionTechnology / 1_000_000
    }
}

extension World {
    /// A grid edge can bridge one transport or water cell.
    public func powerNeighbor(from origin: Position, toward neighbor: Position) -> Position? {
        guard origin.isOnMap, let cell = cell(at: neighbor),
            abs(neighbor.x - origin.x) + abs(neighbor.y - origin.y) == 1
        else { return nil }
        let crosses = buildings[neighbor]?.kind.isTransport == true || cell.terrain == .water
            || cell.terrain == .river
        let target = crosses ? neighbor.offset(neighbor.x - origin.x, neighbor.y - origin.y) : neighbor
        guard let node = buildings[target], node.isGridNode, !node.isLocalWindmill else { return nil }
        return target
    }
}

public struct PowerNetwork: Codable, Equatable, Sendable {
    public internal(set) var grids: [PowerGrid] = []
    public internal(set) var delivered: [Position: Int] = [:]
    private(set) var membership: [Position: Int] = [:]

    public func grid(at origin: Position) -> PowerGrid? {
        guard let index = membership[origin], grids.indices.contains(index) else { return nil }
        return grids[index]
    }

    mutating func settle(overlayActive: Bool) {
        delivered.removeAll(keepingCapacity: true)
        for index in grids.indices { grids[index].settle() }
        if overlayActive { chargeOverlay() }
    }

    mutating func chargeOverlay(unitsPerGrid: Int = 1) {
        for index in grids.indices {
            grids[index].overlayDemand += unitsPerGrid
            _ = grids[index].request(unitsPerGrid)
        }
    }

    /// Each connected component has a stable first origin in the source's column-major order.
    init(world: World) {
        let nodes = world.buildings.values.filter(\.isGridNode).map(\.origin).sorted {
            ($0.x, $0.y) < ($1.x, $1.y)
        }
        for root in nodes where membership[root] == nil {
            let index = grids.count
            var grid = PowerGrid()
            var frontier = [root]
            membership[root] = index
            while let point = frontier.popLast() {
                guard let node = world.buildings[point] else { continue }
                if node.kind == .powerLine { grid.lines += 1 }
                grid.pendingGeneration += node.generation
                if node.isLocalWindmill { continue }
                for neighbor in point.neighbors {
                    guard let target = world.powerNeighbor(from: point, toward: neighbor),
                        membership[target] == nil
                    else { continue }
                    membership[target] = index
                    frontier.append(target)
                }
            }
            grids.append(grid)
        }
    }

    init() {}

    /// Preserve counters on intact components. Changed components inherit production from their sources.
    mutating func remap(in world: World) {
        var updated = PowerNetwork(world: world)
        let oldGroups = Dictionary(grouping: membership.keys) { membership[$0] }
        let newGroups = Dictionary(grouping: updated.membership.keys) { updated.membership[$0] }
        for (index, points) in newGroups {
            guard let index, let first = points.first, let old = membership[first],
                let previous = oldGroups[old], Set(points) == Set(previous)
            else { continue }
            updated.grids[index] = grids[old]
            for point in points { updated.delivered[point] = delivered[point] }
        }
        self = updated
    }
}

extension Simulation {
    /// A layer query never reserves power or changes the order of providers.
    public func powerAccess(at point: Position) -> PowerAccess {
        guard point.isOnMap else { return .unavailable }
        var access = PowerAccess.unavailable
        for provider in world.providers where point.isNear(provider) {
            guard let grid = power.grid(at: provider), grid.remaining > 0 else { continue }
            if world.buildings[provider]?.kind == .substation { return .industrial }
            access = .localOnly
        }
        return access
    }

    mutating func requestPower(_ amount: Int, at point: Position, excludingWindmills: Bool = false) -> Bool {
        guard amount >= 0 else { return false }
        var seen = Set<Int>()
        var sources: [(provider: Position, index: Int, available: Int)] = []
        for provider in world.providers where point.isNear(provider) {
            if excludingWindmills && world.buildings[provider]?.kind == .windmill { continue }
            guard let index = power.membership[provider], seen.insert(index).inserted else { continue }
            let available = power.grids[index].remaining
            if available >= amount {
                _ = power.grids[index].request(amount)
                power.delivered[provider, default: 0] += amount
                return true
            }
            sources.append((provider, index, available))
        }
        guard let first = sources.first else { return false }
        let total = sources.reduce(0) { $0 + $1.available }
        guard total > 0 else {
            power.grids[first.index].demand += amount
            return false
        }

        // Assign whole units by largest remainder, with provider order breaking ties.
        let portions = sources.map { source in (amount * source.available).quotientAndRemainder(dividingBy: total) }
        var shares = portions.map(\.quotient)
        let leftover = amount - shares.reduce(0, +)
        let priority = portions.indices.sorted { lhs, rhs in
            let left = portions[lhs].remainder
            let right = portions[rhs].remainder
            return left == right ? lhs < rhs : left > right
        }
        for index in priority.prefix(leftover) { shares[index] += 1 }

        let served = total >= amount
        for (source, share) in zip(sources, shares) where share > 0 {
            if served {
                _ = power.grids[source.index].request(share)
                power.delivered[source.provider, default: 0] += share
            } else {
                // Count unmet demand once, without using any of the remaining supply.
                power.grids[source.index].demand += share
            }
        }
        return served
    }

    mutating func generatePower(at origin: Position) {
        guard let plant = world.buildings[origin], let index = power.membership[origin] else { return }
        let running: Bool
        switch plant.kind {
        case .windmill: running = withdraw(.jobs, amount: 10, at: origin)
        case .solarPlant: running = withdraw(.jobs, amount: 50, at: origin)
        case .coalPlant: running = fuelCoalPlant(plant)
        default: return
        }
        let output = running ? plant.ratedOutput : 0
        world.buildings[origin]?.generation = output
        power.grids[index].pendingGeneration += output
        if plant.kind == .windmill, running {
            var cycle = plant.windmillCycle ?? AnimationCycle()
            cycle.elapse(yearDuration: clock.yearDuration(for: clock.speed))
            _ = cycle.advance(stages: 3, interval: .milliseconds(plant.isLocalWindmill ? 160 : 120))
            world.buildings[origin]?.windmillCycle = cycle
        }
    }

    private mutating func fuelCoalPlant(_ plant: Building) -> Bool {
        let origin = plant.origin
        var fuel = plant.inventory
        if fuel.coal < 100_000 {
            for point in loadingSites(for: plant) {
                guard let link = world.buildings[point], link.inventory.coal > 0 else {
                    continue
                }
                guard withdraw(.jobs, amount: 18, at: origin) else { break }
                let loaded = (link.inventory.coal + 1) / 2
                fuel.coal += loaded
                world.buildings[point]?.inventory.coal -= loaded
                world[origin].pollution += 1
                break
            }
        }
        if fuel.jobs + 110 < 2_000 && withdraw(.jobs, amount: 110, at: origin) { fuel.jobs += 110 }
        let running = fuel.coal > 44 && fuel.jobs > 100
        if running {
            fuel.coal -= 44
            fuel.jobs -= 100
            accounts.coalUsed += 44
            world[origin].pollution += 20
        }
        world.buildings[origin]?.inventory = fuel
        return running
    }
}
