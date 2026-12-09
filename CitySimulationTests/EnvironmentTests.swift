import Foundation
import Testing

@testable import CitySimulation

struct EnvironmentTests {
    let point = Position(40, 40)

    @Test("A spreading fire updates newly burning cells later in the same traversal")
    func spread() throws {
        var city = Simulation.clearing()
        let market = point.offset(1, 0)
        try city.build(.market, at: market)
        city.world[point].terrain = .fire(days: 200)
        city.world.fires[point]?.scaledGrace = .zero
        // After the eight axis draws this seed selects spread, east and a roll of 31.
        city.random = .splitMix64V1(state: 208)
        city.step()
        #expect(city.events == [.fireStarted(day: 1, origin: market)])
        #expect(city.world.markets.isEmpty && city.world.fires.count == 5)
        for cell in market.square(side: 2) {
            guard case .fire(let days) = city.world[cell].terrain else {
                Issue.record("Expected the market footprint to burn")
                continue
            }
            #expect((1...1_200).contains(days))
            #expect(city.world.fires[cell]?.remainingGrace == .seconds(15))
        }
    }

    @Test("Fire grace survives fractional days, speed changes and a blocking dialog")
    func speedChange() {
        var city = Simulation.clearing()
        city.clock.selectSpeed(.slow)
        city.ignite(at: point)
        city.advance(by: .milliseconds(25))
        #expect(city.world.fires[point]?.remainingGrace == .milliseconds(14_975))
        city.clock.selectSpeed(.fast)
        city.clock.suspend(for: .blockingDialog)
        let before = city
        city.advance(by: .seconds(30))
        #expect(city == before)
        city.clock.endSuspension(for: .blockingDialog)
        city.advance(by: .seconds(1))
        #expect(city.day == 1_200)
        #expect(city.world.fires[point]?.remainingGrace == .milliseconds(13_975))
    }

    @Test("A08 · Parks clean only above ten and coverage protects the entire market")
    func parkAndProtection() throws {
        var city = Simulation.clearing(technology: 2_000)
        try city.build(.park, at: point)
        city.world[point].pollution = 11
        city.step()
        #expect(city.world[point].pollution == 11)
        city.step()
        #expect(city.world[point].pollution == 10)
        city.step()
        city.step()
        #expect(city.world[point].pollution == 10)

        let market = Position(20, 20)
        try city.build(.market, at: market)
        city.world[market].coverage = .fire
        let before = city
        #expect(city.attemptIgnition(at: market.offset(1, 1), draw: 0) == false)
        #expect(city == before)
        city.world[market].coverage = []
        #expect(city.attemptIgnition(at: market, draw: 80) == false)
        #expect(city.attemptIgnition(at: market.offset(1, 1), draw: 79) == true)
        #expect(city.world.markets.isEmpty)
        #expect(city.world.fires.count == 4)
        #expect(city.events == [.fireStarted(day: 4, origin: market)])
    }

    @Test("A47 · Fire grace counts only active time across pause, help and restoration")
    func grace() throws {
        var city = Simulation.clearing()
        try city.clock.setYearDuration(.seconds(1_200), for: .medium)
        for _ in 0..<88 { city.step() }
        city.ignite(at: point)
        city.advance(by: .seconds(10))
        #expect(city.day == 98)
        #expect(city.world.fires[point]?.remainingGrace == .seconds(5))
        city.clock.pause()
        let paused = city
        city.clock.suspend(for: .blockingDialog)
        city.advance(by: .seconds(60))
        city.clock.endSuspension(for: .blockingDialog)
        #expect(city == paused)
        let data = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        city.clock.resume()
        restored.clock.resume()
        city.advance(by: .seconds(1))
        #expect(city.day == 99 && city.technology.level == 2)
        city.advance(by: .milliseconds(3_999))
        #expect(city.world.fires[point]?.remainingGrace == .milliseconds(1))
        #expect(city.world.fires[point]?.canSpread == false)
        city.advance(by: .milliseconds(1))
        restored.advance(by: .seconds(5))
        #expect(restored == city)
        #expect(city.world.fires[point]?.canSpread == true)
        #expect(city.history.count == 1)
    }

    @Test("The fire warning stays active until the last burning tile begins recovery")
    func activeFireWarning() {
        var city = Simulation.clearing()
        let first = Position(20, 20)
        let second = Position(21, 20)
        #expect(!city.world.hasActiveFire)
        city.ignite(at: first)
        city.ignite(at: second)
        #expect(city.world.hasActiveFire)
        city.world[first].terrain = .burnt
        #expect(city.world.hasActiveFire)
        city.world[second].terrain = .burnt
        #expect(!city.world.hasActiveFire)
        #expect(city.world.fires.count == 2)
    }

    @Test("A fire displaces residents once and recovers only past the burn and recovery limits")
    func recovery() throws {
        var city = Simulation.clearing()
        try city.build(.residenceML, at: point)
        city.world.buildings[point]?.population = 35
        city.ignite(at: point.offset(2, 2))
        #expect(city.populationPool == 135 && city.world.fires.count == 9)
        city.world[point].terrain = .fire(days: 6_000)
        city.step()
        #expect(city.world[point].terrain == .fire(days: 6_001))
        city.step()
        #expect(city.world[point].terrain == .burnt)
        let start = try #require(city.world.fires[point]?.recoveryDays)
        #expect((1...2_000).contains(start))
        city.world.fires[point]?.recoveryDays = 11_999
        city.step()
        #expect(city.world[point].terrain == .burnt)
        city.step()
        #expect(city.world[point].isClear && city.world.fires[point] == nil)
    }

    @Test("Pollution disperses on day three and the map border divides by 64")
    func dispersal() {
        var city = Simulation.clearing()
        city.world[point].pollution = 160
        city.world[Position(0, 90)].pollution = 191
        city.step()
        city.step()
        #expect(city.world[point].pollution == 160)
        city.step()
        #expect(city.world[Position(0, 90)].pollution == 2)
        let levels = point.neighbors.map { city.world[$0].pollution }
        if city.world[point].pollution == 158 {
            #expect(levels.allSatisfy { $0 == 0 })
        } else {
            #expect(city.world[point].pollution == 150)
            #expect(levels.sorted() == [0, 0, 0, 10])
        }
    }

    @Test("Shanties form near markets, consume supplies, reduce tax bases and leave burnt land")
    func shanties() throws {
        var city = Simulation.clearing(technology: 120_000)
        try city.build(.market, at: point)
        city.populationPool = 200
        city.world.install(Building(.commune, at: Position(70, 70)))
        city.updateShanties()
        #expect(city.world.shanties.isEmpty)
        city.populationPool += 5
        city.updateShanties()
        let origin = try #require(city.world.shanties.first)
        #expect(origin.isNear(point))
        #expect(city.world.hasValidOwnership)
        city.world.buildings[point]?.inventory = Inventory(
            food: 51, jobs: 8, coal: 2, goods: 51, ore: 11, steel: 2)
        city.accounts.taxableGoods = 100
        city.accounts.taxableJobs = 10
        city.accounts.taxableCoal = 3
        city.updateShanty(at: origin)
        let stock = Inventory(food: 1, jobs: 3, coal: 1, goods: 1, ore: 1, steel: 1, waste: 16)
        #expect(city.world.buildings[point]?.inventory == stock)
        #expect(city.accounts.taxableJobs == 5 && city.accounts.taxableGoods == 50)
        #expect(city.accounts.taxableCoal == 1 && city.world[origin].pollution == 1)
        city.populationPool = 0
        city.updateShanties()
        #expect(city.world.shanties.isEmpty)
        #expect(origin.square(side: 2).allSatisfy { city.world[$0].terrain == .burnt })
    }
}
