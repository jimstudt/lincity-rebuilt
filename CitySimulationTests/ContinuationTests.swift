import Foundation
import Testing

@testable import CitySimulation

extension Simulation {
    func roundTrip() throws -> Simulation {
        let data = try JSONEncoder().encode(SimulationSnapshot(self))
        return try JSONDecoder().decode(SimulationSnapshot.self, from: data).simulation
    }
}

struct ContinuationTests {
    @Test("A29 · A year-end snapshot preserves generation, construction, trade and accounts")
    func yearEnd() throws {
        var city = Simulation.clearing(technology: 800_000, balance: 10_000_000)
        for _ in 0..<1_197 { city.step() }
        let market = Position(10, 10)
        let wind = Position(15, 10)
        let pad = Position(10, 15)
        let port = Position(50, 50)
        let track = Position(49, 50)
        for y in 50...53 { city.world[Position(54, y)].terrain = .river }
        try city.build(.market, at: market)
        try city.build(.windmill, at: wind)
        try city.build(.rocketPad, at: pad)
        try city.build(.port, at: port)
        try city.build(.track, at: track)
        city.world.buildings[track]?.inventory.steel = 11
        city.world.buildings[market]?.inventory = Inventory(jobs: 20_000, goods: 20_000, steel: 1_000)
        city.setTrade(.exchange, for: .coal, enabled: false, at: market)
        city.setTrade(.importing, for: .coal, enabled: true, at: port)
        city.setTrade(.exporting, for: .steel, enabled: true, at: port)
        city.surveyCoal()
        city.step()
        try #require(city.day == 1_198)
        #expect(city.power.grid(at: wind)?.pendingGeneration ?? 0 > 0)
        #expect(city.world.buildings[pad]?.inventory.jobs == 1_000)
        #expect(city.world.buildings[track]?.inventory.coal == 32)
        #expect(city.world.buildings[track]?.inventory.steel == 6)
        #expect(city.world.isSurveyed && city.sustainability.tradeInterrupted)

        var restored = try city.roundTrip()
        #expect(restored == city)
        for offset in 1...2 {
            try applyCommands(to: &city, offset: offset)
            try applyCommands(to: &restored, offset: offset)
            try compare(city, restored)
        }
        #expect(city.day == 1_200 && city.sustainability.tradeFreeYears == 0)
        #expect(city.lastYear?.operating.rocketPads == 400)
        #expect(city.lastYear?.hasTraded == true)
        #expect(city.power.grids[0].overlayDemand == 1)
        #expect(city.world.buildings[market]?.exchange.contains(.coal) == false)
        #expect(city.world.buildings[port]?.imports == [.coal])
        #expect(city.world.buildings[port]?.exports == [.steel])
    }

    private func applyCommands(to city: inout Simulation, offset: Int) throws {
        if offset == 1 {
            city.setPowerOverlay(mainMap: true, overview: true)
            try city.build(.track, at: Position(80, 80))
        } else {
            try city.bulldoze(at: Position(80, 80))
        }
        city.step()
    }

    @Test("A61 · Same-seed village replay ignores frame batching and extra inspections")
    func village() throws {
        var first = Simulation(seed: 0xA61, speed: .slow, start: .village)
        var second = Simulation(seed: 0xA61, speed: .slow, start: .village)
        try compare(first, second)
        let site = try #require(World.positions.first { $0.isBuildable && first.world[$0].isClear })
        let market = try #require(first.world.markets.first)
        for day in 1...100 {
            switch day {
            case 1:
                try first.build(.track, at: site)
                try second.build(.track, at: site)
            case 25:
                first.setTrade(.exchange, for: .ore, enabled: false, at: market)
                second.setTrade(.exchange, for: .ore, enabled: false, at: market)
            case 50:
                try first.bulldoze(at: site)
                try second.bulldoze(at: site)
            default: break
            }
            first.advance(by: .milliseconds(50))
            second.advance(by: .milliseconds(17))
            for point in [site, market, second.world.startingFocus, Position(day - 1, 0)] {
                _ = second.world.cell(at: point)
                _ = second.world.building(at: point)
                _ = second.powerAccess(at: point)
                _ = second.starvationBand(at: point)
                _ = second.world.coalBand(at: point)
            }
            second.advance(by: .milliseconds(33))
            try compare(first, second)
        }
        #expect(first.day == 100)
    }

    @Test("A62 · A restored fire, rotating transport searches and competing homes replay for 1,200 days")
    func activeFire() throws {
        var city = Simulation.clearing()
        city.clock.selectSpeed(.slow)
        let left = Position(10, 10)
        let right = Position(14, 10)
        let track = Position(13, 10)
        let fire = Position(40, 40)
        try city.build(.track, at: track)
        for home in [left, right] {
            try city.build(.residenceML, at: home)
            city.world.buildings[home]?.population = 10
            city.world.buildings[home]?.isFed = true
        }
        city.populationPool = 0
        city.ignite(at: fire)
        for _ in 0..<50 {
            city.deposit(.food, amount: 12, at: left)
            city.step()
        }
        try #require(city.world.fires[fire]?.remainingGrace == .milliseconds(12_500))
        try #require(!city.cursors.withdrawals.isEmpty && !city.cursors.deposits.isEmpty)
        let fed = [left, right].filter { city.world.buildings[$0]?.isFed == true }
        #expect(fed.count == 1)
        var restored = try city.roundTrip()
        try compare(city, restored)
        var sawSpread = false
        // Provide food through the one shared track. The shuffled first consumer gets first claim.
        for offset in 1...1_200 {
            if offset == 260 {
                for site in [fire.offset(-1, -2), fire.offset(1, -1), fire.offset(0, 1), fire.offset(-2, 0)] {
                    try city.build(.market, at: site)
                    try restored.build(.market, at: site)
                }
            }
            city.deposit(.food, amount: 12, at: left)
            restored.deposit(.food, amount: 12, at: left)
            city.advance(by: .milliseconds(50))
            restored.advance(by: .milliseconds(13))
            restored.advance(by: .milliseconds(37))
            try compare(city, restored)
            if city.events.count > 1 { sawSpread = true }
        }
        #expect(city.day == 1_250 && city.lastYear != nil)
        #expect(city.world.fires[fire]?.canSpread == true)
        #expect(sawSpread)
    }

    /// Stop at the first divergent day and keep the failure report smaller than a full map dump.
    private func compare(_ reference: Simulation, _ candidate: Simulation) throws {
        var expected = reference.random
        var actual = candidate.random
        let next = expected.next()
        let restoredNext = actual.next()
        try #require(next == restoredNext, "Random stream at day \(reference.day)")
        try #require(reference.events == candidate.events, "Events at day \(reference.day)")
        let equal = reference == candidate
        try #require(equal, "City state diverged on day \(reference.day)")
    }
}
