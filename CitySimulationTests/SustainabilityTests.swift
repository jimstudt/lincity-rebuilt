import Testing

@testable import CitySimulation

struct SustainabilityTests {
    @Test("A09 and A68 · Both population boundaries are inclusive", arguments: [5_849, 5_850, 6_150, 6_151])
    func population(count: Int) {
        var progress = Sustainability()
        progress.populationBaseline = 6_000
        progress.stablePopulationYears = 12
        progress.assessPopulation(count)
        let qualifies = (5_850...6_150).contains(count)
        #expect(progress.stablePopulationYears == (qualifies ? 13 : 0))
        #expect(progress.populationBaseline == (qualifies ? 6_000 : count))
    }

    @Test("A69 · Technology retains its high through exactly a one percent drop")
    func technology() {
        var progress = Sustainability()
        progress.assessTechnology(600_000)
        #expect(progress.technologyHigh == 600_000)
        progress.assessTechnology(594_000)
        #expect(progress.stableTechnologyYears == 2 && progress.technologyHigh == 600_000)
        progress.assessTechnology(593_999)
        #expect(progress.stableTechnologyYears == 0 && progress.technologyHigh == 593_999)
        progress.assessTechnology(499_999)
        progress.assessTechnology(499_999)
        #expect(progress.stableTechnologyYears == 0)
    }

    @Test("A10 · Qualification announces once, lapses with lost fire coverage and can recur")
    func eligibility() throws {
        var city = Simulation.clearing(technology: 600_000)
        city.populationPool = 6_000
        city.sustainability = Sustainability(
            extractionFreeYears: 180, tradeFreeYears: 180, stableMoneyYears: 60,
            stablePopulationYears: 60, stableTechnologyYears: 120, fireCoverageYears: 57,
            populationBaseline: 6_000, technologyHigh: 600_000
        )
        city.assessSustainability()
        #expect(city.sustainability.fireCoverageYears == 60)
        #expect(city.sustainability.qualifies)
        let before = city
        for _ in 0..<2 { #expect(city.sustainability.qualifies) }
        #expect(city == before)
        city.assessSustainability()
        #expect(city.events == [.sustainabilityAchieved(day: 0)])
        let site = Position(20, 20)
        try city.build(.market, at: site)
        city.treasury = 0
        city.assessSustainability()
        #expect(!city.sustainability.qualifies && city.sustainability.fireCoverageYears == 0)
        city.world[site].coverage = .fire
        for _ in 0..<20 { city.assessSustainability() }
        #expect(city.sustainability.qualifies && city.events.count == 2)
    }

    @Test("Annual checks consume interruptions once and check fire coverage every third year")
    func annualChecks() throws {
        var city = Simulation.clearing(balance: 20_000)
        city.sustainability.previousBalance = city.treasury
        let site = Position(20, 20)
        try city.build(.landfill, at: site)
        try city.build(.track, at: site.offset(-1, 0))
        city.sustainability.extractionFreeYears = 10
        city.sustainability.fireCoverageYears = 6
        for _ in 0..<1_200 { city.step() }
        #expect(city.sustainability.extractionFreeYears == 0)
        #expect(city.sustainability.fireCoverageYears == 6)
        #expect(city.sustainability.stableMoneyYears == 0)
        try city.bulldoze(at: site.offset(-1, 0))
        for _ in 0..<2_400 { city.step() }
        #expect(city.sustainability.extractionFreeYears == 2)
        #expect(city.sustainability.tradeFreeYears == 3)
        #expect(city.sustainability.fireCoverageYears == 0)
        #expect(city.sustainability.stableMoneyYears == 1)
    }
}
