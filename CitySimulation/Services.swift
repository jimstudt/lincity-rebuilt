public struct Coverage: OptionSet, Codable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let fire = Self(rawValue: 1)
    public static let health = Self(rawValue: 2)
    public static let cricket = Self(rawValue: 4)
}

private struct Service {
    let coverage: Coverage
    let range: Int
    let jobs: Int
    let goods: Int

    var coverageInputs: Inventory {
        Inventory(jobs: jobs * Simulation.coverageInterval, goods: goods * Simulation.coverageInterval)
    }
}

extension BuildingKind {
    public static let monumentConstructionJobs = 350_000
    public static let monumentResearchTechnologyLimit = 400_000

    /// Coverage extends from origin − radius through origin + radius − 1.
    public var serviceCoverageRadius: Int? { service?.range }

    fileprivate var service: Service? {
        switch self {
        case .fireStation: Service(coverage: .fire, range: 18, jobs: 6, goods: 2)
        case .healthCentre: Service(coverage: .health, range: 15, jobs: 6, goods: 40)
        case .cricketPitch: Service(coverage: .cricket, range: 10, jobs: 8, goods: 2)
        default: nil
        }
    }

    /// Stock spent by this facility on each successful coverage refresh.
    public var serviceCoverageInputs: Inventory? { service?.coverageInputs }
}

extension Position {
    func neighborhood(radius: Int) -> [Self] {
        let xs = max(0, x - radius)..<min(Simulation.worldSide, x + radius)
        let ys = max(0, y - radius)..<min(Simulation.worldSide, y + radius)
        return ys.flatMap { row in xs.map { column in Position(column, row) } }
    }
}

extension Simulation {
    static let coverageInterval = 300
    static let coverageRefreshPhase = 75

    /// The first scheduled coverage refresh after the current day.
    public var nextCoverageDay: Int {
        let elapsed = (day + Self.coverageInterval - Self.coverageRefreshPhase) % Self.coverageInterval
        return day + Self.coverageInterval - elapsed
    }

    mutating func updateService(at point: Position) {
        guard var building = world.buildings[point], let service = building.kind.service else { return }
        switch building.kind {
        case .healthCentre: accounts.operating.health += 2
        case .fireStation: accounts.operating.fire += 1
        case .cricketPitch: accounts.operating.cricket += 1
        default: return
        }
        for (resource, dailyUse) in [(Commodity.jobs, service.jobs), (.goods, service.goods)] {
            let batch = dailyUse + 1
            if building.inventory[resource] < dailyUse * Self.daysPerYear - batch,
                withdraw(resource, amount: batch, at: point)
            {
                building.inventory[resource] += batch
            }
        }
        world.buildings[point] = building
    }

    mutating func refreshCoverage() {
        let animationTime = artworkTime
        for point in World.positions where !world[point].coverage.isEmpty { world[point].coverage = [] }
        for point in World.positions {
            guard let building = world.buildings[point], let service = building.kind.service else { continue }
            let inputs = service.coverageInputs
            guard building.inventory.jobs >= inputs.jobs, building.inventory.goods >= inputs.goods else { continue }
            world.buildings[point]?.inventory.jobs -= inputs.jobs
            world.buildings[point]?.inventory.goods -= inputs.goods
            if (building.kind == .fireStation || building.kind == .cricketPitch),
                building.coverageAnimationFrame(at: animationTime) == nil
            {
                world.buildings[point]?.coverageAnimationStarted = animationTime
            }
            for cell in point.neighborhood(radius: service.range) {
                world[cell].coverage.formUnion(service.coverage)
            }
        }
    }

    mutating func updateUniversityIntake() {
        let universities = world.buildings.values.count { $0.kind == .university }
        let schools = world.buildings.values.count { $0.kind == .school }
        universityIntake = universities == 0 ? 50 : min(100, 20 * schools / universities)
    }

    mutating func updateEducation(at point: Position) {
        guard var building = world.buildings[point] else { return }
        var stock = building.inventory
        var research = 0
        switch building.kind {
        case .school:
            accounts.operating.schools += 2
            if stock.jobs < 350 && withdraw(.jobs, amount: 50, at: point) { stock.jobs += 50 }
            if stock.goods < 125 && withdraw(.goods, amount: 75, at: point) { stock.goods += 75 }
            if stock.jobs >= 200 && stock.goods >= 75 {
                stock.jobs -= 200
                stock.goods -= 75
                research = 2
            }
        case .university:
            accounts.operating.universities += 23
            if stock.jobs < 5_000 && withdraw(.jobs, amount: 260, at: point) { stock.jobs += 260 }
            if stock.goods < 7_000 {
                for amount in [760, 150, 37] where withdraw(.goods, amount: amount, at: point) {
                    stock.goods += amount
                    break
                }
            }
            if stock.jobs >= 250 && stock.goods >= 750 {
                stock.jobs -= 250
                stock.goods -= 750
                accounts.goodsUsed += 750
                if day % 100 <= universityIntake { research = 4 }
            }
        case .monument:
            let constructionJobs = BuildingKind.monumentConstructionJobs
            if stock.jobs < constructionJobs && withdraw(.jobs, amount: 100, at: point) { stock.jobs += 100 }
            if stock.jobs >= constructionJobs && technology.level < BuildingKind.monumentResearchTechnologyLimit
                && day % 3 == 1
            {
                if building.researchDelay > technology.level / 10_000 - 2 {
                    research = 1
                    building.researchDelay = 0
                } else {
                    building.researchDelay += 1
                }
            }
        default: return
        }
        if research > 0 {
            technology.addResearch(research)
            building.technologyProduced += research
            building.activity += 1
        }
        building.inventory = stock
        building.finishPeriod(on: day)
        world.buildings[point] = building
    }
}

extension Building {
    public func coverageAnimationFrame(at time: Duration) -> Int? {
        guard let start = coverageAnimationStarted, start >= .zero, time >= start else { return nil }
        let elapsed = time - start
        switch kind {
        case .cricketPitch where elapsed < .milliseconds(5_250):
            return 1 + Int(elapsed / .milliseconds(750))
        case .fireStation where elapsed < .seconds(5):
            let tick = Int(elapsed / .milliseconds(250))
            if tick < 6 { return 1 + tick }
            if tick <= 16 { return 7 }
            return tick - 9
        default: return nil
        }
    }

    mutating func finishPeriod(on day: Int, length: Int = Simulation.daysPerMonth) {
        if day.isMultiple(of: length) {
            previousActivity = activity
            activity = 0
        }
    }
}
