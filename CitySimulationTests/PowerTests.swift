import Foundation
import Testing

@testable import CitySimulation

struct PowerTests {
    let station = Position(30, 30)
    let wind = Position(26, 30)

    @Test("A86 · North and west coal loading require the same crew", arguments: [0, 17, 18])
    func coalLoading(jobs: Int) throws {
        for point in [station.offset(-1, 1), station.offset(1, -1)] {
            var city = Simulation.clearing(technology: 200_000)
            try city.build(.coalPlant, at: station)
            try city.build(.track, at: point)
            city.world.buildings[point]?.inventory = Inventory(jobs: jobs, coal: 11)
            city.step()
            let staffed = jobs == 18
            let remaining = Inventory(jobs: staffed ? 0 : jobs, coal: staffed ? 5 : 11)
            #expect(city.world.buildings[point]?.inventory == remaining)
            #expect(city.world.buildings[station]?.inventory.coal == (staffed ? 6 : 0))
            #expect(city.world[station].pollution == (staffed ? 1 : 0))
            #expect(city.accounts.taxableJobs == (staffed ? 18 : 0))
        }
    }

    @Test("A44 · Paused restoration retains the next overlay charge without applying it early")
    func pausedOverlay() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.substation, at: station)
        city.setPowerOverlay(mainMap: true, overview: false)
        city.setPowerOverlay(mainMap: false, overview: false)
        city.step()
        #expect(city.power.grids[0].demand == 0)
        city.setPowerOverlay(mainMap: false, overview: true)
        city.clock.pause()
        let data = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        restored.step()
        #expect(restored == city)
        restored.clock.resume()
        restored.step()
        #expect(restored.power.grids[0].demand == 1)
        restored.setPowerOverlay(mainMap: false, overview: false)
        restored.step()
        #expect(restored.power.grids[0].demand == 0)
    }

    @Test("A100 · Prefer the first grid that can cover a request on its own")
    func providerOrder() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.windmill, at: wind)
        try city.build(.substation, at: station)
        city.power.grids[0].remaining = 4
        city.power.grids[1].remaining = 5
        #expect(city.requestPower(5, at: station) == true)
        #expect(city.power.grids.map(\.remaining) == [4, 0])
        #expect(city.power.grids.map(\.demand) == [0, 5])
        #expect(city.power.delivered == [station: 5])
    }

    @Test("A100 · Split requests proportionally and round in provider order",
          arguments: [(90, 30, 100, 75, 25), (5, 5, 7, 4, 3), (4, 5, 9, 4, 5)])
    func sharedPower(example: (Int, Int, Int, Int, Int)) throws {
        let (west, east, request, westShare, eastShare) = example
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.windmill, at: wind)
        try city.build(.substation, at: station)
        city.power.grids[0].remaining = west
        city.power.grids[1].remaining = east
        #expect(city.requestPower(request, at: station) == true)
        #expect(city.power.grids.map(\.remaining) == [west - westShare, east - eastShare])
        #expect(city.power.grids.map(\.demand) == [westShare, eastShare])
        #expect(city.power.delivered == [wind: westShare, station: eastShare])
    }

    @Test("A100 · Duplicate providers count once and insufficient supply stays untouched")
    func sharedPowerShortage() throws {
        let secondStation = station.offset(0, -4)
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.windmill, at: wind)
        try city.build(.substation, at: station)
        try city.build(.substation, at: secondStation)
        for y in 26...30 { try city.build(.powerLine, at: Position(29, y)) }
        try #require(city.power.grids.count == 2)
        city.power.grids[0].remaining = 30
        city.power.grids[1].remaining = 60

        #expect(city.requestPower(100, at: station) == false)
        #expect(city.power.grids.map(\.remaining) == [30, 60])
        #expect(city.power.grids.map(\.demand) == [33, 67])
        #expect(city.power.delivered.isEmpty)

        #expect(city.requestPower(90, at: station, excludingWindmills: true) == false)
        #expect(city.power.grids.map(\.remaining) == [30, 60])
        #expect(city.power.grids.map(\.demand) == [33, 157])
        #expect(city.power.delivered.isEmpty)

        #expect(city.requestPower(90, at: station) == true)
        #expect(city.power.delivered == [wind: 30, station: 60])
    }

    @Test("A100 · Two early windmills can power a full HL residence")
    func windmillsPowerFullHouse() throws {
        let secondWind = station.offset(4, 0)
        var city = Simulation.clearing(technology: 67_000)
        try city.build(.windmill, at: wind)
        try city.build(.windmill, at: secondWind)
        try city.build(.residenceHL, at: station)
        city.world.buildings[station]?.population = 200
        city.world.buildings[station]?.isFed = true
        city.power.grids[0].remaining = 480
        city.power.grids[1].remaining = 480

        city.updateResidence(at: station)

        #expect(city.world.buildings[station]?.isPowered == true)
        #expect(city.power.delivered == [wind: 315, secondWind: 315])
    }

    @Test("A23 · Losses precede demand and only a complete request debits the grid")
    func settlement() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.substation, at: station)
        for x in 27...29 { try city.build(.powerLine, at: Position(x, 30)) }
        try #require(city.power.grids.count == 1)
        city.power.grids[0].pendingGeneration = 100
        city.power.grids[0].demand = 80
        city.step()
        let grid = city.power.grids[0]
        #expect(grid.lines == 3 && grid.remaining == 97)
        #expect(grid.margin == 17 && grid.status == .marginal)
        let home = Position(39, 39)
        #expect(city.requestPower(98, at: home) == false)
        #expect(city.power.grids[0].remaining == 97)
        #expect(city.requestPower(97, at: home) == true)
        #expect(city.power.grids[0].remaining == 0)
        #expect(city.power.grids[0].demand == 195)
        #expect(city.power.delivered[station] == 97)
        city.step()
        #expect(city.power.delivered.isEmpty && city.power.grids[0].status == .deficit)
    }

    @Test("A33 · Repeated paused inspection and layer changes draw no power")
    func inspection() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.substation, at: station)
        city.power.grids[0].remaining = 25
        city.clock.pause()
        let before = city
        for _ in 0..<10 {
            city.setPowerOverlay(mainMap: true, overview: true)
            #expect(city.powerAccess(at: station) == .industrial)
            #expect(city.powerAccess(at: Position(40, 30)) == .unavailable)
            #expect(city.world.building(at: station)?.kind == .substation)
            city.advance(by: .seconds(60))
            city.setPowerOverlay(mainMap: false, overview: false)
        }
        #expect(city == before)
    }

    @Test("A34 · Survey is paid once and exposes the three coal bands")
    func survey() {
        var city = Simulation.clearing()
        let sites = [Position(0, 0), Position(0, 1), Position(0, 2)]
        for (point, coal) in zip(sites, [0, 4_999, 5_000]) {
            city.world[point].coal = coal
            #expect(city.world.coalBand(at: point) == nil)
        }
        #expect(city.treasury == 0)
        city.surveyCoal()
        city.surveyCoal()
        #expect(city.treasury == -1_000_000)
        #expect(sites.compactMap { city.world.coalBand(at: $0) } == [.empty, .low, .high])
    }

    @Test("A43 · Ten active days cost ten units across either or both views")
    func overlay() throws {
        var initial = Simulation.clearing(technology: 30_000)
        try initial.build(.windmill, at: wind)
        try initial.build(.market, at: Position(20, 30))
        initial.step()
        for (main, overview) in [(false, false), (false, true), (true, true)] {
            var city = initial
            city.setPowerOverlay(mainMap: main, overview: overview)
            let charge = main || overview ? 1 : 0
            city.clock.selectSpeed(main ? .medium : .slow)
            for _ in 0..<10 {
                if main {
                    city.advance(by: .milliseconds(8))
                    city.advance(by: .milliseconds(9))
                } else {
                    city.advance(by: .milliseconds(50))
                }
                #expect(city.power.grids[0].overlayDemand == charge)
                #expect(city.power.grids[0].remaining == 463 - charge)
                #expect(city.requestPower(5, at: station) == true)
                #expect(city.power.grids[0].demand == 5 + charge)
            }
            #expect(city.day == 11)
        }
    }

    @Test("A45 · A grid cannot pay another grid's overlay charge")
    func shortage() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.windmill, at: wind)
        try city.build(.substation, at: station)
        try #require(city.power.grids.count == 2)
        city.power.grids[0].remaining = 25
        city.power.chargeOverlay(unitsPerGrid: 1)
        #expect(city.power.grids.map(\.demand) == [1, 1])
        #expect(city.power.grids.map(\.remaining) == [24, 0])
        #expect(city.powerAccess(at: station) == .localOnly)
        #expect(city.requestPower(10, at: station, excludingWindmills: true) == false)
        #expect(city.power.grids.map(\.demand) == [1, 11])
    }

    @Test("Only one transport or water cell can bridge a line and old windmills remain independent")
    func connections() throws {
        for crossing in [BuildingKind.track, .water] {
            var city = Simulation.clearing(technology: 450_000)
            try city.build(.windmill, at: wind)
            try city.build(.powerLine, at: Position(25, 30))
            try city.build(.powerLine, at: Position(23, 30))
            #expect(city.power.grids.count == 2)
            try city.build(crossing, at: Position(24, 30))
            #expect(city.power.grids.count == 1)
            try city.bulldoze(at: Position(24, 30), confirmed: true)
            #expect(city.power.grids.count == 2)
            city.technology = Technology(level: 449_999)
            try city.build(.windmill, at: Position(21, 30))
            try city.build(.powerLine, at: Position(21, 29))
            #expect(city.power.grids.count == 4)
        }
    }

    @Test("Solar and coal production are deferred and require labor and fuel")
    func generation() throws {
        var city = Simulation.clearing(technology: 500_000, balance: 5_000_000)
        try city.build(.solarPlant, at: station)
        try city.build(.coalPlant, at: Position(50, 50))
        try city.build(.market, at: Position(25, 30))
        let coal = Position(50, 50)
        city.world.buildings[coal]?.inventory = Inventory(jobs: 101, coal: 45)
        city.step()
        #expect(city.power.grids.map(\.remaining) == [0, 0])
        #expect(city.power.grids.map(\.pendingGeneration) == [2_700, 33_000])
        #expect(city.world.buildings[coal]?.inventory == Inventory(jobs: 1, coal: 1))
        #expect(city.accounts.coalUsed == 44 && city.world[coal].pollution == 20)
        city.step()
        #expect(city.power.grids.map(\.remaining) == [2_700, 33_000])
        #expect(city.power.grids[1].pendingGeneration == 0)
    }

    @Test("D08 · Partial trade proceeds, market order, resource cursors and pending power resume exactly")
    func replay() throws {
        var city = Simulation.clearing(technology: 200_000)
        try city.build(.windmill, at: wind)
        try city.build(.market, at: station)
        try city.build(.market, at: Position(33, 30))
        let port = Position(60, 60)
        let west = Position(59, 60)
        city.world.install(Building(.port, at: port))
        try city.build(.track, at: west)
        city.setTrade(.exporting, for: .food, enabled: true, at: port)
        city.world.buildings[west]?.inventory.food = 350
        city.setPowerOverlay(mainMap: true, overview: false)
        city.step()
        #expect(city.accounts.exportTax == 1)
        #expect(city.world.buildings[port]?.trade?.exportRemainder == 75)
        #expect(city.deposit(.ore, amount: 10, at: port) == true)
        let data = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        #expect(restored == city)
        for _ in 0..<99 {
            city.step()
            restored.step()
        }
        #expect(city == restored)
        #expect(city.world.buildings[port]?.trade?.previous.exports[.food] == 349)
        #expect(city.accounts.exportTax == 3)
        #expect(city.world.buildings[port]?.trade?.exportRemainder == 49)
    }
}
