import Foundation
import Testing

@testable import CitySimulation

struct ProductionTests {
    let site = Position(40, 40)
    let market = Position(35, 40)
    let west = Position(39, 40)

    @Test("A90 · Pottery shows the shortage pose until the first successful retry")
    func potteryShortagePose() throws {
        var city = Simulation.clearing(technology: 25_000)
        try city.build(.pottery, at: site)
        city.step()
        #expect(city.world.buildings[site]?.closedDays == 20)
        city.world.buildings[site]?.inventory = Inventory(jobs: 70, coal: 42, ore: 220)
        for _ in 0..<20 {
            #expect(city.world.buildings[site]?.workshopAnimationFrame == 0)
            city.step()
        }
        #expect(city.world.buildings[site]?.closedDays == 0)
        let snapshot = try JSONEncoder().encode(SimulationSnapshot(city))
        city = try JSONDecoder().decode(SimulationSnapshot.self, from: snapshot).simulation
        #expect(city.world.buildings[site]?.workshopAnimationFrame == 0)
        city.step()
        let restarted = try #require(city.world.buildings[site])
        #expect((2...5).contains(restarted.workshopAnimationFrame))
        #expect(city.world.buildings[site]?.inventory.goods == 35)
        #expect(city.world[site].pollution == 0)
    }

    @Test("Pottery reserves the lower kiln for a full month and goes quiet with no outlet")
    func potteryKilns() throws {
        var city = Simulation.clearing()
        try city.build(.pottery, at: site)
        func produce() {
            city.world.buildings[site]?.inventory = Inventory(jobs: 70, coal: 42, ore: 220)
            city.step()
        }
        for _ in 1..<Simulation.daysPerMonth { produce() }
        let partial = try #require(city.world.buildings[site])
        #expect((2...5).contains(partial.workshopAnimationFrame))
        produce()
        let full = try #require(city.world.buildings[site])
        #expect(full.previousActivity == Simulation.daysPerMonth)
        #expect((6...10).contains(full.workshopAnimationFrame))
        let data = try JSONEncoder().encode(SimulationSnapshot(city))
        city = try JSONDecoder().decode(SimulationSnapshot.self, from: data).simulation
        #expect(city.world.buildings[site]?.workshopAnimationFrame == full.workshopAnimationFrame)

        city.world.buildings[site]?.inventory.goods = Building.potteryGoodsLimit
        city.step()
        #expect(city.world.buildings[site]?.workshopAnimationFrame == 1)
        for _ in 1..<Simulation.daysPerMonth { produce() }
        let missedDay = try #require(city.world.buildings[site])
        #expect(missedDay.previousActivity == Simulation.daysPerMonth - 1)
        #expect((2...5).contains(missedDay.workshopAnimationFrame))

        for _ in 0..<90 { produce() }
        city.world.buildings[site]?.inventory = Inventory()
        for _ in 0..<10 { city.step() }
        #expect(city.world.buildings[site]?.workshopAnimationFrame == 0)
        #expect(city.world.buildings[site]?.previousActivity == 90)
    }

    @Test("A89 · Day-40 steel counts even alongside coal, and day 48 requires another transfer",
        arguments: [true, false], [true, false])
    func communeCampfires(steelOn40: Bool, suppliesOn48: Bool) throws {
        var city = Simulation.clearing(technology: 0)
        for _ in 0..<39 { city.step() }
        try city.build(.commune, at: site)
        try city.build(.track, at: west)
        if !steelOn40 { city.world.buildings[west]?.inventory.steel = 128 }

        city.step()
        #expect(city.day == 40)
        #expect(city.world.buildings[west]?.inventory.coal == 2)
        #expect(city.world.buildings[west]?.inventory.steel == (steelOn40 ? 2 : 128))
        #expect(city.world.buildings[site]?.usesAlternateCommuneAnimation != true)

        let snapshot = try JSONEncoder().encode(SimulationSnapshot(city))
        city = try JSONDecoder().decode(SimulationSnapshot.self, from: snapshot).simulation
        for _ in 41...47 { city.step() }
        if !suppliesOn48 {
            let track = try #require(city.world.buildings[west])
            city.world.remove(track)
        }
        city.step()
        #expect(city.day == 48)
        #expect(city.world.buildings[site]?.usesAlternateCommuneAnimation == (steelOn40 && suppliesOn48))
    }

    @Test("An active mill's pollution cycle freezes, restores and ignores frame batching")
    func millCycle() throws {
        var city = Simulation.clearing(technology: 25_000)
        try city.build(.mill, at: site)
        try city.build(.market, at: market)
        city.world.buildings[market]?.inventory = Inventory(food: 50_000, jobs: 50_000, coal: 5_000)
        city.advance(by: .milliseconds(900))
        city.clock.pause()
        let data = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        restored.advance(by: .seconds(60))
        #expect(city == restored)
        city.clock.resume()
        restored.clock.resume()
        city.advance(by: .milliseconds(900))
        #expect(city.world[site].pollution == 0)
        city.step()
        for _ in 0..<55 { restored.step() }
        #expect(city.world[site].pollution == 1)
        #expect(city == restored)
    }

    @Test("Recycling draws startup and processing power and retains the construction bonus")
    func recycling() throws {
        var city = Simulation.clearing(technology: 500_000)
        try city.build(.recycling, at: site)
        try city.build(.substation, at: Position(44, 40))
        try city.build(.market, at: market)
        try city.build(.track, at: west)
        city.technology = Technology(level: 700_000)
        city.power.grids[0].remaining = 750
        city.world.buildings[west]?.inventory.waste = 501
        city.updateWaste(at: site)
        #expect(city.world.buildings[site]?.recycledOrePerBatch == 175)
        #expect(city.world.buildings[site]?.inventory == Inventory(ore: 175, waste: 1))
        #expect(city.power.grids[0].remaining == 0)
        #expect(city.accounts.operating.recycling == 3 && city.accounts.taxableJobs == 10)
    }

    @Test("Schools and completed monuments add research and retain their progress")
    func research() throws {
        var city = Simulation.clearing(technology: 1_000)
        try city.build(.school, at: site)
        try city.build(.monument, at: market)
        city.world.buildings[site]?.inventory = Inventory(jobs: 200, goods: 75)
        city.world.buildings[market]?.inventory.jobs = 350_000
        city.step()
        #expect(city.technology.level == 1_003)
        #expect(city.world.buildings[site]?.inventory == Inventory())
        #expect(city.world.buildings[site]?.technologyProduced == 2)
        #expect(city.world.buildings[market]?.technologyProduced == 1)
        #expect(city.accounts.operating.schools == 2)
    }

    @Test("Pottery uses stored inputs and a blacksmith returns labor on failed delivery")
    func workshops() throws {
        var city = Simulation.clearing(technology: 3_000)
        try city.build(.pottery, at: site)
        city.world.buildings[site]?.inventory = Inventory(jobs: 36, coal: 3, ore: 12)
        city.step()
        #expect(city.world.buildings[site]?.inventory == Inventory(jobs: 1, coal: 1, goods: 35, ore: 1))
        try city.bulldoze(at: site)
        try city.build(.blacksmith, at: site)
        try city.build(.market, at: market)
        city.world.buildings[market]?.inventory = Inventory(jobs: 100, coal: 7, goods: 204_800, steel: 3)
        city.updateWorkshop(at: site)
        city.updateWorkshop(at: site)
        #expect(city.world.buildings[site]?.inventory.goods == 100)
        #expect(city.world.buildings[market]?.inventory.jobs == 100)
        city.world.buildings[market]?.inventory.goods = 0
        city.updateWorkshop(at: site)
        #expect(city.world.buildings[market]?.inventory.goods == 49)
        #expect(city.world.buildings[market]?.inventory.jobs == 65)
    }

    @Test("A24 · Farm output uses construction technology", arguments: [true, false])
    func farm(powered: Bool) throws {
        var city = Simulation.clearing(technology: 500_000)
        try city.build(.farm, at: site)
        try city.build(.market, at: market)
        try city.build(.substation, at: Position(46, 40))
        city.technology = Technology(level: 800_000)
        city.power.grids[0].remaining = powered ? 50 : 0
        city.updateFarm(at: site)
        #expect(city.world.buildings[site]?.farmBonus == 275)
        #expect(city.world.buildings[site]?.fullCrewPoweredFarmOutput == 825)
        #expect(city.world.buildings[market]?.inventory.food == (powered ? 825 : 137))
        #expect(city.accounts.taxableJobs == 14)
    }

    @Test("A99 · Unpowered farm output rises with crew size and failed deliveries return extra workers")
    func smallCrews() throws {
        for (jobs, output) in [(0, 30), (2, 47), (6, 64), (21, 137)] {
            var city = Simulation.clearing()
            try city.build(.farm, at: site)
            try city.build(.market, at: market)
            city.world.buildings[market]?.inventory.jobs = jobs
            city.updateFarm(at: site)
            #expect(city.world.buildings[market]?.inventory.food == output)
            city.world.buildings[market]?.inventory = Inventory(food: 262_144, jobs: 100)
            city.updateFarm(at: site)
            #expect(city.world.buildings[market]?.inventory.jobs == 99)
        }
    }

    @Test("A25 · Fire coverage is half-open and requires both complete inputs")
    func fireCoverage() throws {
        var city = Simulation.clearing(technology: 22_000)
        try city.build(.fireStation, at: site)
        city.world.buildings[site]?.inventory = Inventory(jobs: 1_800, goods: 600)
        city.refreshCoverage()
        #expect(city.world.buildings[site]?.inventory == Inventory())
        let covered = World.positions.filter { city.world[$0].coverage.contains(.fire) }
        #expect(covered == Position(22, 22).square(side: 36))
        let insufficient = Inventory(jobs: 1_799, goods: 600)
        city.world.buildings[site]?.inventory = insufficient
        city.refreshCoverage()
        #expect(city.world.buildings[site]?.inventory == insufficient)
        #expect(World.positions.allSatisfy { city.world[$0].coverage.isEmpty })
    }

    @Test("A26 · A connected tip interrupts the streak even without waste", arguments: [29, 0])
    func waste(waste: Int) throws {
        var city = Simulation.clearing()
        try city.build(.track, at: west)
        try city.build(.landfill, at: site)
        city.world.buildings[west]?.inventory.waste = waste
        city.step()
        #expect(city.world.buildings[site]?.inventory.waste == waste / 10)
        #expect(city.world.buildings[west]?.inventory.waste == waste % 10)
        #expect(city.accounts.hasExtractedOrDumped)
    }

    @Test("A49 · Landfill degradation preserves every original reserve and permanent flag")
    func degradation() throws {
        var city = Simulation.clearing()
        let area = site.square(side: 4)
        for (index, cell) in area.enumerated() { city.world[cell].ore = 10 + 2 * index }
        let before = city
        _ = try city.preview(.landfill, at: site)
        #expect(city == before)
        try city.build(.landfill, at: site)
        city.world.buildings[site]?.inventory.waste = 10_000_000
        for _ in 0..<100 { city.step() }
        #expect(city.world.buildings[site]?.fullSince == 100)
        #expect(World.positions.filter { city.world[$0].wasLandfill } == area)
        for _ in 0..<239_999 { city.step() }
        #expect(city.world.buildings[site]?.kind == .landfill)
        city.step()
        #expect(city.world.buildings[site] == nil)
        #expect(World.positions.filter { city.world[$0].wasLandfill } == area)
        for point in area {
            #expect(city.world[point].isClear)
            #expect(city.world[point].ore == before.world[point].ore)
        }
    }

    @Test("A farm, market, track and household respond to a supply cut and reconnection")
    func supplyChain() throws {
        var city = Simulation.clearing()
        let farm = Position(15, 20)
        let store = Position(20, 20)
        let home = Position(30, 20)
        let gap = Position(26, 20)
        try city.build(.farm, at: farm)
        try city.build(.market, at: store)
        try city.build(.residenceML, at: home)
        city.world.buildings[home]?.population = 10
        for x in 22...29 { try city.build(.track, at: Position(x, 20)) }
        for _ in 0..<250 { city.step() }
        #expect(city.world.buildings[home]?.isFed == true)
        #expect(city.accounts.taxableJobs > 0)
        try city.bulldoze(at: gap)
        for _ in 0..<300 { city.step() }
        #expect(city.world.buildings[home]?.isFed == false)
        #expect(city.world.buildings[store]?.inventory.food ?? 0 > 0)
        #expect(city.month.starvingSum > 0)
        let balance = city.treasury
        try city.build(.track, at: gap)
        for _ in 0..<200 { city.step() }
        #expect(city.world.buildings[home]?.isFed == true)
        #expect(city.treasury == balance - 1)
    }

    @Test("Mines extract one reserve and fill only complete loads")
    func mines() throws {
        for kind in [BuildingKind.oreMine, .coalMine] {
            var city = Simulation.clearing(technology: 85_000)
            try city.build(kind, at: site)
            try city.build(.market, at: market)
            try city.build(.track, at: west)
            city.world[site].coal = 1
            city.updateMine(at: site)
            let coal = kind == .coalMine
            #expect(city.world[site].ore == (coal ? 1_000 : 999))
            #expect(city.world[site].coal == (coal ? 0 : 1))
            #expect(city.world.buildings[west]?.inventory[coal ? .coal : .ore] == (coal ? 64 : 4_096))
            #expect(city.world.buildings[site]?.inventory[coal ? .coal : .ore] == (coal ? 936 : 904))
            #expect(city.accounts.taxableCoal == (coal ? 1_000 : 0))
            #expect(city.accounts.hasExtractedOrDumped)
        }
    }

    @Test("Light industry combines steel and power bonuses while heavy industry can burn coal")
    func industry() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.lightIndustry, at: site)
        #expect(city.world.buildings[site]?.lastGoodsBatch == nil)
        try city.build(.substation, at: Position(44, 40))
        city.power.grids[0].remaining = 4_500
        city.world.buildings[site]?.inventory = Inventory(jobs: 35, ore: 250, steel: 12)
        city.updateIndustry(at: site)
        #expect(city.world.buildings[site]?.inventory == Inventory(jobs: 5, goods: 1_800))
        #expect(city.power.grids[0].remaining == 0)
        #expect(city.world.buildings[site]?.lastGoodsBatch == 1_800)
        #expect(city.world.buildings[site]?.isPowered == true)
        city.updateIndustry(at: site)
        #expect(city.world.buildings[site]?.lastGoodsBatch == 1_800)
        #expect(city.world.buildings[site]?.isPowered == true)
        city = try city.roundTrip()
        #expect(city.world.buildings[site]?.lastGoodsBatch == 1_800)
        #expect(city.world.buildings[site]?.isPowered == true)
        city.world.buildings[site]?.inventory = Inventory(jobs: 35, ore: 250)
        city.updateIndustry(at: site)
        #expect(city.world.buildings[site]?.lastGoodsBatch == 225)
        #expect(city.world.buildings[site]?.isPowered == false)
        try city.bulldoze(at: site, confirmed: true)
        try city.build(.heavyIndustry, at: site)
        try city.build(.market, at: market)
        city.world.buildings[site]?.inventory = Inventory(coal: 20, ore: 170)
        city.updateIndustry(at: site)
        #expect(city.world.buildings[site]?.inventory == Inventory(steel: 10))
        city.world.buildings[site]?.inventory.ore = 170
        city.updateIndustry(at: site)
        #expect(city.world.buildings[site]?.inventory == Inventory(steel: 12))
    }

    @Test("Light industry counts each batch size and freezes the totals at month close")
    func goodsBatchCounts() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.lightIndustry, at: site)
        try city.build(.substation, at: Position(44, 40))
        for (steel, power) in [(0, 0), (0, 0), (12, 0), (0, 2_250)] {
            city.world.buildings[site]?.inventory = Inventory(jobs: 35, ore: 250, steel: steel)
            city.power.grids[0].pendingGeneration = power
            city.step()
        }
        #expect(city.world.buildings[site]?.previousGoodsBatches == nil)
        city = try city.roundTrip()
        while city.day < Simulation.daysPerMonth - 2 { city.step() }
        city.world.buildings[site]?.inventory = Inventory(jobs: 35, ore: 250, steel: 12)
        city.power.grids[0].pendingGeneration = 4_500
        city.step()

        let result = try #require(city.world.buildings[site]?.previousGoodsBatches)
        #expect(GoodsBatch.allCases.map { result[$0] } == [2, 1, 1, 1])
        #expect(try city.roundTrip().world.buildings[site]?.previousGoodsBatches == result)
        city.world.buildings[site]?.inventory = Inventory(jobs: 35, ore: 125)
        city.step()
        #expect(city.world.buildings[site]?.previousGoodsBatches == result)
        while city.day < 2 * Simulation.daysPerMonth - 1 { city.step() }
        let next = try #require(city.world.buildings[site]?.previousGoodsBatches)
        #expect(GoodsBatch.allCases.map { next[$0] } == [1, 0, 0, 0])
    }

    @Test("Older factories skip the unrecorded partial month")
    func legacyGoodsBatchCounts() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.lightIndustry, at: site)
        city.step()
        city.world.buildings[site]?.goodsBatches = nil
        city = try city.roundTrip()
        city.world.buildings[site]?.inventory = Inventory(jobs: 35, ore: 125)
        city.step()
        while city.day < Simulation.daysPerMonth - 1 { city.step() }
        #expect(city.world.buildings[site]?.previousGoodsBatches == nil)
        while city.day < 2 * Simulation.daysPerMonth - 1 { city.step() }
        let counts = try #require(city.world.buildings[site]?.previousGoodsBatches)
        #expect(GoodsBatch.allCases.allSatisfy { counts[$0] == 0 })
    }

    @Test("Heavy industry records actual steel and batch counts by fuel")
    func steelBatchReport() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.heavyIndustry, at: site)
        try city.build(.substation, at: Position(44, 40))
        try city.build(.market, at: market)

        let batches: [(Int, Int, Int, Int, SteelBatchFuel, Int)] = [
            (625, 100, 72, 7_200, .grid, 36),
            (625, 2, 0, 1_400, .grid, 7),
            (340, 100, 40, 0, .coal, 20),
            (425, 100, 0, 0, .unfueled, 5),
        ]
        for (ore, jobs, coal, power, fuel, steel) in batches {
            city.world.buildings[market]?.inventory.jobs = jobs
            city.world.buildings[site]?.inventory = Inventory(coal: coal, ore: ore)
            city.power.grids[0].remaining = power
            city.updateIndustry(at: site)
            #expect(city.world.buildings[site]?.lastSteelBatch == SteelBatch(fuel: fuel, steel: steel))
        }
        #expect(city.world.buildings[site]?.previousSteelBatches == nil)
        city = try city.roundTrip()
        city.world.buildings[site]?.inventory.ore = 1
        while city.day < Simulation.daysPerMonth - 1 { city.step() }
        let report = try #require(city.world.buildings[site]?.previousSteelBatches)
        #expect(SteelBatchFuel.allCases.map { report[$0].batches } == [2, 1, 1])
        #expect(SteelBatchFuel.allCases.map { report[$0].steel } == [43, 20, 5])
        #expect(city.world.buildings[site]?.lastSteelBatch == SteelBatch(fuel: .unfueled, steel: 5))
        #expect(try city.roundTrip().world.buildings[site]?.previousSteelBatches == report)

        while city.day < 2 * Simulation.daysPerMonth - 1 { city.step() }
        let idle = try #require(city.world.buildings[site]?.previousSteelBatches)
        #expect(SteelBatchFuel.allCases.allSatisfy { idle[$0].batches == 0 && idle[$0].steel == 0 })
    }
}
