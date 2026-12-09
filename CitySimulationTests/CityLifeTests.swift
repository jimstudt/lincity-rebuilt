import Foundation
import Testing

@testable import CitySimulation

struct CityLifeTests {
    let home = Position(20, 20)
    let market = Position(25, 20)

    @Test("An empty home still needs a supply connection to be fed and employed")
    func emptyHome() throws {
        var city = Simulation.clearing()
        city.populationPool = 0
        try city.build(.residenceLL, at: home)
        city.step()
        #expect(city.world.buildings[home]?.isFed == false)
        #expect(city.world.buildings[home]?.isEmployed == false)
        try city.build(.market, at: market)
        city.world.buildings[market]?.inventory.food = 1
        city.step()
        #expect(city.world.buildings[home]?.isFed == true)
        #expect(city.world.buildings[home]?.isEmployed == true)
        #expect(city.world.buildings[home]?.lastStarvationDay == nil)
    }

    @Test("Coverage renews on day 75, overlaps and clips at the map border")
    func serviceDay() throws {
        var city = Simulation.clearing(technology: 110_000)
        let clinic = Position(1, 1)
        let pitch = Position(5, 5)
        try city.build(.healthCentre, at: clinic)
        try city.build(.cricketPitch, at: pitch)
        city.world.buildings[clinic]?.inventory = Inventory(jobs: 7_000, goods: 14_000)
        #expect(city.nextCoverageDay == 75)
        city.world.buildings[pitch]?.inventory = Inventory(jobs: 2_400, goods: 600)
        for _ in 0..<74 { city.step() }
        #expect(city.world[clinic].coverage.isEmpty)
        city.step()
        #expect(city.nextCoverageDay == 375)
        #expect(city.world.buildings[clinic]?.inventory == Inventory(jobs: 5_200, goods: 2_000))
        #expect(city.world[Position(0, 0)].coverage == [.health, .cricket])
        #expect(city.world[Position(15, 15)].coverage == .health)
        #expect(city.world[Position(16, 16)].coverage.isEmpty)
        for _ in 0..<300 { city.step() }
        #expect(city.world[clinic].coverage.isEmpty)
    }

    @Test("A02 · Annual settlement closes on day 1,199 and resets on day 1,200")
    func annualClose() throws {
        var city = Simulation.clearing()
        for _ in 0..<1_198 { city.step() }
        city.accounts.taxableJobs = 1_000
        city.accounts.transportCost = 100
        city.step()
        #expect(city.treasury == 66)
        let report = try #require(city.lastYear)
        #expect(report.income == 80 && report.transport == 14)
        city.step()
        #expect(city.day == 1_200 && city.treasury == 66)
        #expect(city.lastYear == report)
        #expect(city.accounts == ResourceAccounts())
    }

    @Test("A03 · Interest uses complete thousands of debt after revenue")
    func interest() {
        var city = Simulation.clearing(balance: -2_999)
        city.accounts.taxableJobs = 1_000
        city.closeYear()
        #expect(city.lastYear?.interest == 30)
        #expect(city.treasury == -2_949)
    }

    @Test("Discounts accumulate across thresholds and services use whole technology bands")
    func discounts() throws {
        var city = Simulation.clearing(technology: 509_999)
        city.accounts.exportTax = 100_100
        city.accounts.taxableGoods = 10_000
        city.accounts.taxableCoal = 555
        city.accounts.operating.health = 10
        city.accounts.operating.fire = 10
        city.accounts.unemployment = 100
        city.accounts.importCost = 999
        city.closeYear()
        let report = try #require(city.lastYear)
        #expect(report.exports == 87_570)
        #expect(report.goods == 125 && report.coal == 111)
        #expect(report.operating.health == 45 && report.operating.fire == 30)
        #expect(report.unemployment == 15 && report.imports == 9)
        #expect(city.treasury == 87_707)
        city.treasury = -2_000_000_000
        city.closeYear()
        #expect(city.lastYear?.interest == 1_000_000)
        #expect(city.treasury == -2_000_000_000)
    }

    @Test("A04 · The monthly peak includes the pool before departures")
    func populationPeak() {
        var stats = PopulationStatistics()
        var pool = 101
        stats.closeMonth(sum: 12_399, pool: &pool, draw: 100)
        #expect(stats.housedAverage == 123)
        #expect(stats.peak == 224 && pool == 91)
    }

    @Test("A05 · Missing today's food is assessed on the following day")
    func hunger() throws {
        var city = Simulation.clearing()
        try city.build(.residenceML, at: home)
        city.world.buildings[home]?.population = 10
        city.world.buildings[home]?.isFed = true
        city.step()
        #expect(city.world.buildings[home]?.isFed == false)
        #expect(city.world.buildings[home]?.lastStarvationDay == nil)
        #expect(city.month.starvingSum == 0)
        city.step()
        #expect(city.world.buildings[home]?.lastStarvationDay == 2)
        #expect(city.month.starvingSum == 10)
        #expect(city.population.starvationDeaths == 0)
    }

    @Test("A07 · University intake includes the cutoff and consumes inputs on both days")
    func university() throws {
        var city = Simulation.clearing(technology: 150_000, balance: 1_000_000)
        for x in [10, 15, 20] { try city.build(.school, at: Position(x, 10)) }
        try city.build(.university, at: home)
        try city.build(.university, at: market)
        for _ in 0..<1_200 { city.step() }
        #expect(city.universityIntake == 30)
        // A midyear school closure must not change intake only for a restored city.
        try city.bulldoze(at: Position(10, 10), confirmed: true)
        let snapshot = try JSONEncoder().encode(city)
        city = try JSONDecoder().decode(Simulation.self, from: snapshot)
        #expect(city.universityIntake == 30)
        for _ in 0..<29 { city.step() }
        city.world.buildings[home]?.inventory = Inventory(jobs: 500, goods: 1_500)
        let before = city.technology.level
        city.step()
        #expect(city.technology.level == before + 4)
        #expect(city.world.buildings[home]?.inventory == Inventory(jobs: 250, goods: 750))
        city.step()
        #expect(city.technology.level == before + 4)
        #expect(city.world.buildings[home]?.inventory == Inventory())
    }

    @Test("A35 · Starvation and employment bands cover the entire residence")
    func welfareBands() throws {
        var city = Simulation.clearing()
        for _ in 0..<100 { city.step() }
        try city.build(.residenceML, at: home)
        let ages: [(Int, StarvationBand)] = [
            (19, .recent), (20, .recovering), (99, .recovering), (100, .healthy),
        ]
        let jobs: [(Int, EmploymentBand)] = [(-21, .low), (-20, .mixed), (9, .mixed), (10, .high)]
        for ((age, hunger), (counter, employment)) in zip(ages, jobs) {
            city.world.buildings[home]?.lastStarvationDay = city.day - age
            city.world.buildings[home]?.employment = counter
            for point in home.square(side: 3) {
                #expect(city.starvationBand(at: point) == hunger)
                #expect(city.employmentBand(at: point) == employment)
            }
        }
        #expect(city.starvationBand(at: market) == nil)
    }

    @Test("A71 · A recovered residence remembers the latest starvation until replacement")
    func recovery() throws {
        var city = Simulation.clearing()
        for _ in 0..<11 { city.step() }
        try city.build(.residenceML, at: home)
        try city.build(.market, at: market)
        city.world.buildings[home]?.population = 35
        city.world.buildings[market]?.inventory.food = 1_000
        city.step()
        #expect(city.world.buildings[home]?.lastStarvationDay == 12)
        city.step()
        city.world.buildings[market]?.inventory.food = 0
        city.step()
        city.world.buildings[market]?.inventory.food = 5_000
        for _ in 0..<20 { city.step() }
        #expect(city.day == 34)
        #expect(city.world.buildings[home]?.lastStarvationDay == 15)
        #expect(city.starvationBand(at: home) == .recent)
        try city.bulldoze(at: home)
        try city.build(.residenceML, at: home)
        #expect(city.world.buildings[home]?.lastStarvationDay == nil)
        #expect(city.starvationBand(at: home) == .healthy)
    }

    @Test("D08 · An operating village replays through annual settlement")
    func villageYear() throws {
        var city = Simulation(seed: 123, start: .village)
        for _ in 0..<1_198 { city.step() }
        #expect(city.accounts.taxableJobs > 0)
        #expect(city.history.count == 11)
        #expect(city.history[0].marketTotals.food > 0)
        let snapshot = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: snapshot)
        for _ in 0..<3 {
            city.step()
            restored.step()
            #expect(city == restored)
        }
        #expect(city.history.count == 12)
        #expect(city.month.sampleCount == 2)
        #expect(city.lastYear?.income ?? 0 > 0)
        #expect(city.world.housedPopulation > 0)
    }
}
