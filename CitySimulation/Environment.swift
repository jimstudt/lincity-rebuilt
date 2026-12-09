public struct FireProgress: Codable, Equatable, Sendable {
    // Store active time scaled like SimulationClock to preserve sub-day fractions.
    var scaledGrace: Duration
    public internal(set) var recoveryDays: Int?
    public var remainingGrace: Duration { scaledGrace / Simulation.daysPerYear }
    public var canSpread: Bool { recoveryDays == nil && scaledGrace == .zero }

    init(recovering: Bool = false) {
        scaledGrace = recovering ? .zero : .seconds(15) * Simulation.daysPerYear
        recoveryDays = recovering ? 0 : nil
    }
}

extension Simulation {
    mutating func randomPosition() -> Position {
        Position(random.index(upperBound: Self.worldSide), random.index(upperBound: Self.worldSide))
    }

    mutating func dispersePollution() {
        // The reference walks map.pollution[x][y] in memory order. A later
        // destination can disperse its newly received pollution on this pass.
        for x in 0..<Self.worldSide {
            for y in 0..<Self.worldSide {
                let point = Position(x, y)
                let amount = world[point].pollution
                guard amount > 0 else { continue }
                if !point.isBuildable {
                    world[point].pollution /= 64
                } else if amount > 10 {
                    let target: Position
                    switch random.index(upperBound: 11) {
                    case 0...2: target = point.offset(0, -1)
                    case 3...5: target = point.offset(1, 0)
                    case 6...7: target = point.offset(0, 1)
                    case 8...9: target = point.offset(-1, 0)
                    default:
                        world[point].pollution -= 2
                        continue
                    }
                    world[point].pollution -= amount / 16
                    world[target].pollution += amount / 16
                }
            }
        }
    }

    mutating func elapseFireGrace(by scaledTime: Duration) {
        guard scaledTime > .zero, !world.fires.isEmpty else { return }
        for point in Array(world.fires.keys) {
            guard let timer = world.fires[point], timer.scaledGrace > .zero else { continue }
            world.fires[point]?.scaledGrace = max(.zero, timer.scaledGrace - scaledTime)
        }
    }

    @discardableResult
    mutating func attemptIgnition(at point: Position, draw: Int? = nil) -> Bool {
        guard point.isOnMap else { return false }
        let roll = draw ?? random.index(upperBound: 100)
        let origin: Position
        let chance: Int
        if let building = world.building(at: point) {
            origin = building.origin
            chance = building.kind.rules.firePercent
        } else if case .shanty(let owner) = world[point].terrain {
            origin = owner
            chance = 25
        } else {
            return false
        }
        guard roll < chance, !world[origin].coverage.contains(.fire) else { return false }
        ignite(at: origin)
        return true
    }

    /// Disaster impacts and confirmed shanty demolition bypass the ordinary ignition roll.
    mutating func ignite(at point: Position) {
        guard point.isOnMap else { return }
        let origin: Position
        let area: [Position]
        if let building = world.building(at: point) {
            origin = building.origin
            area = building.footprint
            populationPool += building.population
            world.remove(building)
        } else if case .shanty(let owner) = world[point].terrain {
            origin = owner
            area = origin.square(side: 2)
        } else {
            origin = point
            area = [point]
        }
        for cell in area {
            world[cell].coverage = []
            world[cell].terrain = .fire(days: 0)
        }
        if !power.grids.isEmpty { power.remap(in: world) }
        events.append(.fireStarted(day: day, origin: origin))
    }

    mutating func updateFire(at point: Position) {
        guard let progress = world.fires[point] else { return }
        switch world[point].terrain {
        case .fire(let elapsed) where elapsed <= 6_000:
            let start = elapsed == 0 ? random.index(upperBound: 1_200) : elapsed
            world[point].terrain = .fire(days: start + 1)
            if progress.canSpread && random.index(upperBound: 150) == 1 {
                let offsets = [(-1, 0), (0, -1), (1, 0), (0, 1)]
                let (dx, dy) = offsets[random.index(upperBound: 4)]
                attemptIgnition(at: point.offset(dx, dy))
            }
        case .fire, .burnt:
            let elapsed = progress.recoveryDays ?? 0
            let start = elapsed == 0 ? random.index(upperBound: 2_000) : elapsed
            if start >= 12_000 {
                world[point].terrain = .grass
            } else {
                world[point].terrain = .burnt
                world.fires[point]?.recoveryDays = start + 1
            }
        default: break
        }
    }
}
