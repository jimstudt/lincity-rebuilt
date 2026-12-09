struct DailyStatistics: Codable, Equatable, Sendable {
    var housed = 0
    var starving = 0
    var unemployed = 0
    var unnaturalDeaths = 0
    var markets = Inventory()
}

public struct MonthlyStatistics: Codable, Equatable, Sendable {
    public internal(set) var closingTreasury = 0
    public internal(set) var closingTechnology = 0
    public internal(set) var closingPool = 0
    // Older histories have only rounded monthly averages for these values.
    public internal(set) var closingPopulation: Int?
    public internal(set) var closingMarkets: Inventory?
    public private(set) var sampleCount = 0
    public private(set) var populationSum = 0
    public private(set) var starvingSum = 0
    public private(set) var unemployedSum = 0
    public private(set) var unnaturalDeaths = 0
    public private(set) var marketTotals = Inventory()

    mutating func record(_ daily: DailyStatistics) {
        sampleCount += 1
        populationSum += daily.housed
        starvingSum += daily.starving
        unemployedSum += daily.unemployed
        unnaturalDeaths += daily.unnaturalDeaths
        // stats.c scales the combined stock before accumulating each day's sample.
        marketTotals.food += daily.markets.food / 1_000
        marketTotals.jobs += daily.markets.jobs / 1_000
        marketTotals.coal += daily.markets.coal / 250
        marketTotals.goods += daily.markets.goods / 500
        marketTotals.ore += daily.markets.ore / 500
        marketTotals.steel += daily.markets.steel / 25
        marketTotals.waste += daily.markets.waste
    }
}

public struct PopulationStatistics: Codable, Equatable, Sendable {
    public private(set) var housedAverage = 0
    public private(set) var peak = 0
    public internal(set) var births = 0
    public internal(set) var naturalDeaths = 0
    public internal(set) var pollutionDeaths = 0
    public internal(set) var starvationDeaths = 0
    public internal(set) var unemployedDays = 0
    public internal(set) var pollutionHistory = 0.0
    public internal(set) var starvationHistory = 0.0
    public internal(set) var unemploymentHistory = 0.0

    mutating func closeMonth(sum: Int, pool: inout Int, draw: Int?) {
        housedAverage = sum / Simulation.daysPerMonth
        peak = max(peak, housedAverage + pool)
        if pool > 100, let draw, draw < pool { pool -= 10 }
        pool = max(0, pool)
    }

    mutating func decayHistory() {
        pollutionHistory -= pollutionHistory / 100
        starvationHistory -= starvationHistory / 100
        unemploymentHistory -= unemploymentHistory / 100
    }
}

public enum StarvationBand: Sendable { case recent, recovering, healthy }
public enum EmploymentBand: Sendable { case low, mixed, high }

extension BuildingKind {
    public var isResidence: Bool { residenceLimit != nil }

    public var residenceLimit: Int? {
        switch self {
        case .residenceLL: 50
        case .residenceML, .residenceLH: 100
        case .residenceHL, .residenceMH: 200
        case .residenceHH: 400
        default: nil
        }
    }

    /// The daily birth roll before health, crowding and additional goods and power.
    public var residenceBaseBirthDenominator: Int? {
        switch self {
        case .residenceLL: 1_300
        case .residenceML, .residenceHH: 100
        case .residenceHL: 225
        case .residenceLH: 1_900
        case .residenceMH: 150
        default: nil
        }
    }

    fileprivate static let baseResidenceDeathRoll = 816

    /// The natural death roll for a fed residence at its crowding threshold with zero pollution.
    public var naturalDeathDenominatorAtCrowdingThreshold: Int? {
        guard let residents = residenceLimit else { return nil }
        // Even a pollution value of zero gives a risk threshold of one.
        return Self.baseResidenceDeathRoll - 1 - residenceDeathModifier(for: residents) - residents / 4
    }

    fileprivate func residenceDeathModifier(for residents: Int) -> Int {
        switch self {
        case .residenceLL: residents * 8
        case .residenceML: residents * 3
        case .residenceHL, .residenceHH: residents
        case .residenceLH: residents * 5
        case .residenceMH: residents / 2
        default: 0
        }
    }
}

extension Building {
    public var birthRollDenominator: Int { 100 + birthModifier }
}

extension Simulation {
    public func starvationBand(at point: Position) -> StarvationBand? {
        guard let home = world.building(at: point), home.kind.residenceLimit != nil else { return nil }
        guard let last = home.lastStarvationDay else { return .healthy }
        switch day - last {
        case ..<20: return .recent
        case ..<100: return .recovering
        default: return .healthy
        }
    }

    public func employmentBand(at point: Position) -> EmploymentBand? {
        guard let home = world.building(at: point), home.kind.residenceLimit != nil else { return nil }
        switch home.employment {
        case ..<(-20): return .low
        case ..<10: return .mixed
        default: return .high
        }
    }

    mutating func updateResidence(at point: Position) {
        guard var home = world.buildings[point], let limit = home.kind.residenceLimit else { return }
        let coverage = world[point].coverage
        let health = coverage.contains(.health)
        let cricket = coverage.contains(.cricket)
        var good = 30 + (health ? 15 : 0) + (cricket ? 20 : 0)
        var bad = 35
        if coverage.contains(.fire) { good += 15 } else { bad += 5 }
        let pollution = world[point].pollution
        let risk = pollution / 50 + 1
        let range = BuildingKind.baseResidenceDeathRoll - home.deathModifier - risk
        let death = range > 1 ? random.index(upperBound: range) : 2
        var people = home.population
        if people > 0 && death < risk {
            if death == 0 {
                people -= 1
                population.naturalDeaths += 1
            } else if !health || (risk > 10 && random.index(upperBound: 4) == 0) {
                people -= 1
                daily.unnaturalDeaths += 1
                population.pollutionDeaths += 1
                population.pollutionHistory += 1
                bad += 100
            }
        }
        if home.isFed && home.isEmployed && random.index(upperBound: home.birthRollDenominator) == 1
            && people > 0
        {
            people += 1
            population.births += 1
            good += 50
        }
        home.birthModifier = (home.kind.residenceBaseBirthDenominator ?? 100) - 100 + (health ? 5 : 0)
        home.deathModifier = 0
        if !home.isFed && people > 0 {
            if random.index(upperBound: 20) == 1 {
                people -= 1
                daily.unnaturalDeaths += 1
                population.starvationDeaths += 1
                population.starvationHistory += 1
            }
            daily.starving += people
            bad += 250
            home.deathModifier += 100
            home.lastStarvationDay = day
        }

        home.deathModifier += home.kind.residenceDeathModifier(for: people)
        switch home.kind {
        case .residenceHL: good += 40
        case .residenceHH: good += 100
        default: break
        }
        if people > limit {
            people -= 1
            populationPool += 1
            home.birthModifier += home.kind == .residenceLL || home.kind == .residenceLH ? 20 : 10
        }
        daily.housed += people

        home.isPowered = requestPower(30 + 3 * people, at: point)
        if home.isPowered {
            home.hadPower = true
            good += 10
        } else {
            bad += home.hadPower ? 65 : 15
        }
        home.isFed = withdraw(.food, amount: people, at: point)
        if home.isFed { good += 10 }
        let swing = 15 + (health ? 10 : 0) + (cricket ? 4 : 0)
        let workers = people * (45 + (home.employment > 0 ? swing : -swing)) / 100
        home.hadHouseholdGoods = false
        if deposit(.jobs, amount: workers, at: point) {
            home.isEmployed = true
            home.employment = min(10, home.employment + 1)
            good += 20
            if withdraw(.goods, amount: people / 4, at: point) {
                home.hadHouseholdGoods = true
                good += 10
                if requestPower(people / 2, at: point) {
                    good += 5
                    home.birthModifier += 10
                    if withdraw(.goods, amount: people / 4, at: point) { good += 5 }
                } else {
                    bad += 5
                }
            }
        } else if home.employment < 10 {
            home.isEmployed = false
            home.employment = max(-300, home.employment - 11)
            daily.unemployed += people
            let previousYears = population.unemployedDays / Self.daysPerYear
            population.unemployedDays += people
            population.unemploymentHistory += Double(
                population.unemployedDays / Self.daysPerYear - previousYears)
            accounts.unemployment += people
            bad += 70
        } else {
            home.employment -= 20
            bad += 50
        }
        home.deathModifier += people / 4
        bad += people / 2 + pollution / 20
        good += populationPool / 27
        let move = random.index(upperBound: (good + bad) * 20)
        if move < bad && people > 10 {
            people -= 1
            populationPool += 1
        } else if populationPool > 0 && move > (good + bad) * 19 + bad {
            people += 1
            populationPool -= 1
        }
        home.population = people
        world.buildings[point] = home
    }
}
