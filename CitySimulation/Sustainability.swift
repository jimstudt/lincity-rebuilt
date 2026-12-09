public struct Sustainability: Codable, Equatable, Sendable {
    static let minimumTechnology = 500_000
    public internal(set) var extractionFreeYears = 0
    public internal(set) var tradeFreeYears = 0
    public internal(set) var stableMoneyYears = 0
    public internal(set) var stablePopulationYears = 0
    public internal(set) var stableTechnologyYears = 0
    public internal(set) var fireCoverageYears = 0

    public internal(set) var previousBalance = 0
    public internal(set) var populationBaseline = 0
    public internal(set) var technologyHigh = 0
    var extractionInterrupted = false
    var tradeInterrupted = false

    public var qualifies: Bool {
        extractionFreeYears >= 180 && tradeFreeYears >= 180 && stableMoneyYears >= 60
            && stablePopulationYears >= 60 && stableTechnologyYears >= 120 && fireCoverageYears >= 60
    }

    mutating func assessPopulation(_ count: Int) {
        if count >= 5_000 && abs(count - populationBaseline) <= populationBaseline / 40 {
            stablePopulationYears += 1
        } else {
            stablePopulationYears = 0
            populationBaseline = count
        }
    }

    mutating func assessTechnology(_ level: Int) {
        if level >= Self.minimumTechnology && technologyHigh - level <= technologyHigh / 100 {
            stableTechnologyYears += 1
            technologyHigh = max(technologyHigh, level)
        } else {
            stableTechnologyYears = 0
            technologyHigh = level
        }
    }
}

extension Simulation {
    mutating func assessSustainability() {
        let wasEligible = sustainability.qualifies
        // The annual assessment follows dispatch. Consume each interruption once,
        // even when it happens on the first day of a financial year.
        sustainability.extractionFreeYears =
            sustainability.extractionInterrupted ? 0 : sustainability.extractionFreeYears + 1
        sustainability.tradeFreeYears =
            sustainability.tradeInterrupted ? 0 : sustainability.tradeFreeYears + 1
        sustainability.extractionInterrupted = false
        sustainability.tradeInterrupted = false
        sustainability.stableMoneyYears =
            treasury < sustainability.previousBalance ? 0 : sustainability.stableMoneyYears + 1
        sustainability.previousBalance = treasury
        sustainability.assessPopulation(population.housedAverage + populationPool)
        sustainability.assessTechnology(technology.level)
        if day.isMultiple(of: 3 * Self.daysPerYear) {
            sustainability.fireCoverageYears =
                world.hasFireCoverage ? sustainability.fireCoverageYears + 3 : 0
        }
        if sustainability.qualifies && !wasEligible {
            events.append(.sustainabilityAchieved(day: day))
        }
    }
}

extension World {
    var hasFireCoverage: Bool {
        for building in buildings.values {
            switch building.kind {
            case .powerLine, .oreMine, .rocketPad, .monument, .water: continue
            default:
                if !self[building.origin].coverage.contains(.fire) { return false }
            }
        }
        for point in shanties where !self[point].coverage.contains(.fire) { return false }
        for point in fires.keys where !self[point].coverage.contains(.fire) {
            if case .fire = self[point].terrain { return false }
        }
        return true
    }
}
