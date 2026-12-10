import Testing

@testable import CitySimulation

struct ResourceTests {
    let market = Position(20, 20)
    let link = Position(19, 20)

    @Test(
        "Successful searches rotate independently by size and direction",
        arguments: [BuildingKind.pottery, .residenceML, .farm])
    func rotation(kind: BuildingKind) throws {
        var city = Simulation.clearing()
        try city.build(kind, at: market)
        let north = market.offset(0, -1)
        let next = market.offset(1, -1)
        for point in [north, next] {
            try city.build(.track, at: point)
            city.world.buildings[point]?.inventory.food = 10
        }
        #expect(city.withdraw(.food, amount: 3, at: market) == true)
        #expect(city.deposit(.ore, amount: 4, at: market) == true)
        #expect(city.withdraw(.food, amount: 5, at: market) == true)
        #expect(city.world.buildings[north]?.inventory == Inventory(food: 7, ore: 4))
        #expect(city.world.buildings[next]?.inventory == Inventory(food: 5))
    }

    @Test("A connected full track burns waste locally after balancing")
    func wasteBurn() throws {
        var city = Simulation.clearing()
        for point in [market, link] {
            try city.build(.track, at: point)
            city.world.buildings[point]?.inventory.waste = 1_024
        }
        city.updateTransport(at: market)
        #expect(city.world.buildings[market]?.inventory.waste == 1_004)
        #expect(city.world.buildings[link]?.inventory.waste == 1_024)
        #expect(city.world[market].pollution == 1)
    }

    @Test("Only west and north connections trade and each direction earns technology once")
    func portConnections() throws {
        var city = Simulation.clearing()
        city.world.install(Building(.port, at: market))
        for resource in Commodity.portOptions {
            city.setTrade(.importing, for: resource, enabled: true, at: market)
            city.setTrade(.exporting, for: resource, enabled: true, at: market)
        }
        let north = market.offset(0, -1)
        let east = market.offset(4, 0)
        for point in [link, north, east] { try city.build(.track, at: point) }
        city.step()
        let trade = try #require(city.world.buildings[market]?.trade)
        #expect(
            trade.current.imports == [.food: 2_048, .coal: 3_200, .ore: 4_096, .goods: 6_144, .steel: 12_800])
        #expect(
            trade.current.exports == [.food: 1_024, .coal: 1_600, .ore: 2_048, .goods: 3_072, .steel: 6_400])
        #expect(city.world.buildings[east]?.inventory == Inventory())
        #expect(city.technology.level == 2)
        #expect(city.accounts.importCost == 28_288 && city.accounts.exportTax == 141)
    }

    @Test("A19 · Food needs stock to spare and both market offsets below ten")
    func food() throws {
        var city = Simulation.clearing()
        try city.build(.market, at: market)
        city.world.buildings[market]?.inventory.food = 10
        let home = Position(29, 29)
        #expect(city.withdraw(.food, amount: 10, at: home) == false)
        #expect(city.world.buildings[market]?.inventory.food == 10)
        city.world.buildings[market]?.inventory.food = 11
        #expect(city.withdraw(.food, amount: 10, at: Position(30, 20)) == false)
        #expect(city.withdraw(.food, amount: 10, at: home) == true)
        #expect(city.world.buildings[market]?.inventory.food == 1)
    }

    @Test("A20 · Successful withdrawals account for jobs, goods and waste once")
    func accounting() throws {
        var city = Simulation.clearing()
        try city.build(.market, at: market)
        let home = Position(24, 24)
        city.world.buildings[market]?.inventory = Inventory(jobs: 15, goods: 11)
        #expect(city.withdraw(.jobs, amount: 10, at: home) == false)
        #expect(city.accounts.taxableJobs == 0)
        city.world.buildings[market]?.inventory.jobs = 16
        #expect(city.withdraw(.jobs, amount: 10, at: home) == true)
        #expect(city.withdraw(.goods, amount: 10, at: home) == true)
        #expect(city.world.buildings[market]?.inventory == Inventory(jobs: 6, goods: 1, waste: 3))
        #expect(city.accounts.taxableJobs == 10)
        #expect(city.accounts.taxableGoods == 10 && city.accounts.goodsUsed == 10)
    }

    @Test("Available jobs matches the largest single withdrawal from local supply")
    func availableJobs() {
        var city = Simulation.clearing()
        city.world.install(Building(.blacksmith, at: market))
        let westMarket = market.offset(-9, 0)
        let eastMarket = market.offset(5, 0)
        let distantMarket = market.offset(10, 0)
        let north = market.offset(0, -1)
        let corner = market.offset(-1, -1)
        for point in [westMarket, eastMarket, distantMarket] {
            city.world.install(Building(.market, at: point))
        }
        for point in [link, north, corner] {
            city.world.install(Building(.track, at: point))
        }
        city.world.buildings[westMarket]?.inventory.jobs = 53
        city.world.buildings[eastMarket]?.inventory.jobs = 52
        city.world.buildings[distantMarket]?.inventory.jobs = 2_000
        city.world.buildings[link]?.inventory.jobs = 15
        city.world.buildings[north]?.inventory.jobs = 19
        city.world.buildings[corner]?.inventory.jobs = 100

        #expect(city.jobsAvailable(at: market) == 35)
        #expect(city.withdraw(.jobs, amount: 36, at: market) == false)
        #expect(city.withdraw(.jobs, amount: 35, at: market) == true)
        city.world.buildings[eastMarket]?.inventory.jobs = 50
        #expect(city.jobsAvailable(at: market) == 34)
        #expect(city.withdraw(.jobs, amount: 34, at: market) == true)
        #expect(city.jobsAvailable(at: market) == 33)
    }

    @Test("A21 · Edge transport combines stock atomically and skips corners")
    func transportFallback() throws {
        var city = Simulation.clearing()
        let north = Position(20, 19)
        let corner = Position(19, 19)
        try city.build(.pottery, at: market)
        for point in [north, link, corner] { try city.build(.track, at: point) }
        city.world.buildings[north]?.inventory.food = 4
        city.world.buildings[link]?.inventory.food = 5
        city.world.buildings[corner]?.inventory.food = 100
        let before = city
        #expect(city.withdraw(.food, amount: 10, at: market) == false)
        #expect(city == before)
        #expect(city.withdraw(.food, amount: 9, at: market) == true)
        #expect(city.world.buildings[north]?.inventory.food == 0)
        #expect(city.world.buildings[link]?.inventory.food == 0)
        #expect(city.world.buildings[corner]?.inventory.food == 100)
        #expect(city.deposit(.food, amount: 4_096, at: market) == true)
        let full = city
        #expect(city.deposit(.food, amount: 1, at: market) == false)
        #expect(city == full)
    }

    @Test("A22 · Transport retains the averaging remainder on the active cell")
    func redistribution() throws {
        var city = Simulation.clearing()
        try city.build(.track, at: market)
        try city.build(.track, at: link)
        city.world.buildings[market]?.inventory.food = 7
        city.world.buildings[link]?.inventory.food = 2
        city.updateTransport(at: market)
        #expect(city.world.buildings[market]?.inventory.food == 5)
        #expect(city.world.buildings[link]?.inventory.food == 4)
    }

    @Test("A93 · Mixed transport shares raw amounts up to each tile's capacity", arguments: [true, false])
    func cappedRedistribution(roadUpdates: Bool) throws {
        var city = Simulation.clearing(technology: 180_000)
        try city.build(.road, at: market)
        try city.build(.track, at: link)
        city.world.buildings[market]?.inventory.ore = 16_384
        city.updateTransport(at: roadUpdates ? market : link)
        #expect(city.world.buildings[market]?.inventory.ore == 12_288)
        #expect(city.world.buildings[link]?.inventory.ore == 4_096)
    }

    @Test("A93 · Three transport cells share the remainder after the track fills")
    func cappedRedistributionWithThreeCells() throws {
        var city = Simulation.clearing(technology: 180_000)
        let rail = market.offset(1, 0)
        try city.build(.road, at: market)
        try city.build(.track, at: link)
        try city.build(.rail, at: rail)
        city.world.buildings[market]?.inventory.ore = 16_384
        city.world.buildings[rail]?.inventory.ore = 10_001
        city.updateTransport(at: market)
        #expect(city.world.buildings[market]?.inventory.ore == 11_145)
        #expect(city.world.buildings[link]?.inventory.ore == 4_096)
        #expect(city.world.buildings[rail]?.inventory.ore == 11_144)
    }

    @Test("A94 · Market exchange respects track rounding and cannot grow an old surplus")
    func cappedMarketExchange() throws {
        var city = Simulation.clearing()
        try city.build(.market, at: market)
        try city.build(.track, at: link)
        for stock in [131_071, 131_072, 190_000] {
            city.world.buildings[market]?.inventory.ore = stock
            city.world.buildings[link]?.inventory.ore = 4_096
            city.exchange(at: market, with: link)
            #expect(city.world.buildings[market]?.inventory.ore == stock)
            #expect(city.world.buildings[link]?.inventory.ore == 4_096)
        }
        city.world.buildings[link]?.inventory.ore = 0
        city.exchange(at: market, with: link)
        #expect(city.world.buildings[market]?.inventory.ore == 185_904)
        #expect(city.world.buildings[link]?.inventory.ore == 4_096)
    }

    @Test("A95 · Upkeep cannot create waste past transport capacity", arguments: [BuildingKind.road, .rail])
    func fullWasteUpkeep(kind: BuildingKind) throws {
        var city = Simulation.clearing(technology: 180_000)
        let capacity = try #require(kind.capacity)
        try city.build(kind, at: link)
        let stock = Inventory(goods: 10, steel: 10, waste: capacity.waste)
        city.world.buildings[link]?.inventory = stock
        city.updateTransport(at: link) // On day zero both wear intervals are due.
        #expect(city.world.buildings[link]?.inventory == stock)

        city.world.buildings[link]?.inventory.waste -= 1
        city.updateTransport(at: link)
        #expect(city.world.buildings[link]?.inventory == Inventory(goods: 9, steel: 10, waste: capacity.waste))
    }

    @Test(
        "A52 and A53 · Market exchange operates in both directions or neither", arguments: [0, 1_000],
        [true, false])
    func exchange(initial: Int, enabled: Bool) throws {
        var city = Simulation.clearing(technology: 180_000)
        try city.build(.market, at: market)
        try city.build(.rail, at: link)
        city.setTrade(.exchange, for: .food, enabled: enabled, at: market)
        city.world.buildings[market]?.inventory.food = initial
        city.world.buildings[link]?.inventory.food = 1_000 - initial
        city.exchange(at: market, with: link)
        #expect(city.world.buildings[market]?.inventory.food == (enabled ? 888 : initial))
        #expect(city.world.buildings[link]?.inventory.food == (enabled ? 112 : 1_000 - initial))
    }

    @Test("A54 · Waste and nearby trade remain active when all exchange controls are off")
    func automaticWaste() throws {
        var city = Simulation.clearing(technology: 180_000)
        try city.build(.market, at: market)
        try city.build(.rail, at: link)
        for resource in Commodity.marketOptions {
            city.setTrade(.exchange, for: resource, enabled: false, at: market)
        }
        #expect(city.setTrade(.exchange, for: .waste, enabled: false, at: market) == false)
        city.world.buildings[market]?.inventory.waste = 1_000
        city.exchange(at: market, with: link)
        #expect(city.world.buildings[market]?.inventory.waste == 750)
        #expect(city.world.buildings[link]?.inventory.waste == 250)
        #expect(city.deposit(.food, amount: 30, at: Position(24, 24)) == true)
        #expect(city.withdraw(.food, amount: 10, at: Position(15, 15)) == true)
        #expect(city.world.buildings[market]?.inventory.food == 20)
    }

    @Test("A55 · Configuration is per owner and port imports precede exports")
    func tradeSettings() throws {
        var city = Simulation.clearing()
        let second = Position(30, 30)
        try city.build(.market, at: market)
        try city.build(.market, at: second)
        #expect(city.world.buildings[market]?.exchange.count == 6)
        city.setTrade(.exchange, for: .food, enabled: false, at: market.offset(1, 1))
        #expect(city.world.buildings[market]?.exchange.contains(.food) == false)
        #expect(city.world.buildings[second]?.exchange.count == 6)

        let port = Position(40, 40)
        let west = port.offset(-1, 0)
        city.world.install(Building(.port, at: port))
        try city.build(.track, at: west)
        #expect(city.world.buildings[port]?.imports.isEmpty == true)
        #expect(city.world.buildings[port]?.exports.isEmpty == true)
        #expect(city.setTrade(.importing, for: .jobs, enabled: true, at: port) == false)
        for (buy, sell, expected) in [
            (false, false, 100), (true, false, 1_074), (false, true, 50), (true, true, 537),
        ] {
            var trial = city
            trial.world.buildings[west]?.inventory.food = 100
            trial.setTrade(.importing, for: .food, enabled: buy, at: port)
            trial.setTrade(.exporting, for: .food, enabled: sell, at: port)
            trial.step()
            #expect(trial.world.buildings[west]?.inventory.food == expected)
            #expect(trial.technology.level == (buy ? 1 : 0) + (sell ? 1 : 0))
            #expect(trial.accounts.importCost == (buy ? 974 : 0))
            #expect(trial.accounts.hasTraded == (buy || sell))
        }
    }

    @Test("Rail and road upkeep consumes materials and produces waste and pollution")
    func upkeep() throws {
        var city = Simulation.clearing(technology: 180_000)
        let rail = Position(10, 10)
        try city.build(.road, at: link)
        try city.build(.rail, at: rail)
        for point in [link, rail] { city.world.buildings[point]?.inventory = Inventory(goods: 10, steel: 5) }
        for _ in 0..<128 { city.step() }
        #expect(city.accounts.transportCost == 512)
        #expect(city.world[rail].pollution == 4 && city.world[link].pollution == 6)
        #expect(city.world.buildings[rail]?.inventory == Inventory(goods: 2, steel: 4, waste: 9))
        #expect(city.world.buildings[link]?.inventory == Inventory(goods: 6, steel: 5, waste: 4))
    }
}
