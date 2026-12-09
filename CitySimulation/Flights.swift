public enum CityEvent: Codable, Equatable, Sendable {
    case fireStarted(day: Int, origin: Position)
    case sustainabilityAchieved(day: Int)
    case launchReady(day: Int, origin: Position)
    case launchResult(day: Int, origin: Position, outcome: LaunchOutcome)
    case evacuationComplete(day: Int, total: Int)
}

public enum LaunchOutcome: Codable, Equatable, Sendable {
    case failed
    case unmanned
    case evacuation(passengers: Int)
}

public struct FlightStatistics: Codable, Equatable, Sendable {
    public internal(set) var attempts = 0
    public internal(set) var consecutiveSuccesses = 0
    public internal(set) var evacuated = 0
}

public struct RocketPad: Codable, Equatable, Sendable {
    public enum Stage: Sendable { case foundation, assembly, integration, preparation, ready, flown }

    public internal(set) var progress = 0
    public internal(set) var hasFlown = false
    public var stage: Stage {
        if hasFlown { return .flown }
        switch progress {
        case ..<25: return .foundation
        case ..<60: return .assembly
        case ..<90: return .integration
        case ..<100: return .preparation
        default: return .ready
        }
    }
}

extension Simulation {
    public mutating func takeEvents() -> [CityEvent] {
        let pending = events
        events.removeAll()
        return pending
    }

    mutating func updateRocket(at point: Position) {
        guard var pad = world.buildings[point], var rocket = pad.rocket, !rocket.hasFlown else { return }
        accounts.operating.rocketPads += 200
        if pad.inventory.jobs < 10_000 && withdraw(.jobs, amount: 1_010, at: point) {
            pad.inventory.jobs += 1_000
        }
        if pad.inventory.goods < 500_000 {
            // The reference's smaller deliveries credit different quantities than they withdraw.
            for (requested, stored) in [(10_010, 10_000), (1_000, 2_000), (200, 500)] {
                if withdraw(.goods, amount: requested, at: point) {
                    pad.inventory.goods += stored
                    break
                }
            }
        }
        if pad.inventory.steel < 12_000 {
            for quantity in [510, 100, 25] where withdraw(.steel, amount: quantity, at: point) {
                pad.inventory.steel += quantity
                break
            }
        }
        if rocket.progress < 100, pad.inventory.jobs >= 10_000,
            pad.inventory.goods >= 500_000, pad.inventory.steel >= 12_000
        {
            pad.inventory.jobs -= 10_000
            pad.inventory.goods -= 500_000
            pad.inventory.steel -= 12_000
            accounts.goodsUsed += 500_000
            rocket.progress += 1
            if rocket.stage == .ready { events.append(.launchReady(day: day, origin: point)) }
        }
        pad.rocket = rocket
        world.buildings[point] = pad
    }

    /// Only an explicit launch command consumes a ready pad. Deferring leaves it ready.
    @discardableResult
    public mutating func launch(at point: Position) -> LaunchOutcome? {
        resolveLaunch(at: point)
    }

    mutating func resolveLaunch(
        at point: Position, technologyDraw: Int? = nil, reliabilityDraw: Int? = nil,
        startingIndex: Int? = nil
    ) -> LaunchOutcome? {
        guard let pad = world.building(at: point), pad.rocket?.stage == .ready else { return nil }
        let origin = pad.origin
        world.buildings[origin]?.rocket?.hasFlown = true
        flights.attempts += 1
        let outcome: LaunchOutcome
        let techRoll = technologyDraw ?? random.index(upperBound: 1_000_000)
        if techRoll > technology.level
            || (reliabilityDraw ?? random.index(upperBound: 100)) > flights.attempts * 15 + 25
        {
            flights.consecutiveSuccesses = 0
            outcome = .failed
        } else {
            flights.consecutiveSuccesses += 1
            if flights.consecutiveSuccesses <= 5 {
                outcome = .unmanned
            } else {
                let passengers = boardPassengers(startingIndex: startingIndex)
                flights.evacuated += passengers
                outcome = .evacuation(passengers: passengers)
            }
        }
        events.append(.launchResult(day: day, origin: origin, outcome: outcome))
        if outcome == .failed {
            crash(near: pad)
        } else if case .evacuation = outcome, populationPool == 0, world.housedPopulation == 0 {
            events.append(.evacuationComplete(day: day, total: flights.evacuated))
        }
        return outcome
    }

    private mutating func boardPassengers(startingIndex: Int?) -> Int {
        let homes = world.buildings.values.filter { $0.kind.residenceLimit != nil && $0.population > 0 }
            .map(\.origin).sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        var seats = 1_000
        if !homes.isEmpty {
            let start = startingIndex ?? random.index(upperBound: homes.count)
            var occupied = homes.count
            while seats > 0 && occupied > 0 {
                for offset in homes.indices {
                    let point = homes[(start + offset) % homes.count]
                    guard let residents = world.buildings[point]?.population, residents > 0 else { continue }
                    world.buildings[point]?.population = residents - 1
                    if residents == 1 { occupied -= 1 }
                    seats -= 1
                    if seats == 0 { break }
                }
            }
        }
        let fromPool = min(seats, populationPool)
        populationPool -= fromPool
        return 1_000 - seats + fromPool
    }

    private mutating func crash(near pad: Building) {
        let center = pad.origin.offset(random.index(upperBound: 40) - 20, random.index(upperBound: 40) - 20)
        let protectedArea = pad.footprint
        for _ in 0..<20 {
            let target = center.offset(random.index(upperBound: 20) - 10, random.index(upperBound: 20) - 10)
            if target.isOnMap && target.x > 0 && target.y > 0 && !protectedArea.contains(target) {
                ignite(at: target)
            }
        }
    }
}
