import Testing

@testable import CitySimulation

struct RouteTests {
    let path = (1...5).map { Position($0, 10) }

    @Test("A32 · Reusing track is free and cancellation leaves no edits")
    func reuse() throws {
        var city = Simulation.clearing()
        try city.build(.track, at: path[1])
        let before = city
        let short = Array(path.prefix(3))
        let preview = try city.planRoute(.track, along: short)
        #expect(preview.cost == 2 && preview.reused == 1)
        city.cancelRoute()
        #expect(city == before)
        try city.planRoute(.track, along: short)
        try city.confirmRoute()
        #expect(city.treasury == before.treasury - 2)
        #expect(city.world.transportNeighbors(at: path[1]) == [path[2], path[0]])
        #expect(throws: ConstructionError.invalidRoute) { try city.confirmRoute() }
        #expect(city.treasury == before.treasury - 2)
    }

    @Test("Power lines and parks build straight, reuse matching tiles and stop at obstructions",
          arguments: [BuildingKind.powerLine, .park])
    func straightRoutes(kind: BuildingKind) throws {
        let technology = 200_000
        var city = Simulation.clearing(technology: technology, balance: 200_000)
        let bent = [path[0], path[1], path[1].offset(0, 1)]
        #expect(throws: ConstructionError.invalidRoute) { try city.planRoute(kind, along: bent) }
        #expect(city.routePreview == nil)

        let price = kind.price(at: technology)
        let first = try city.planRoute(kind, along: Array(path.prefix(2)))
        #expect(first.cost == 2 * price)
        try city.confirmRoute()
        if kind == .powerLine {
            #expect(city.power.grid(at: path[0])?.lines == 2)
            #expect(city.power.grids.count == 1)
        }

        try city.build(.track, at: path[3])
        let extended = try city.planRoute(kind, along: path, overwrite: true)
        #expect(extended.reused == 2 && extended.cost == price && extended.replacements == 0)
        #expect(extended.blockedPosition == path[3])
        let balance = city.treasury
        try city.confirmRoute()
        #expect(city.treasury == balance - price)
        #expect(city.world.buildings[path[2]]?.kind == kind)
        #expect(city.world.buildings[path[3]]?.kind == .track)
        #expect(city.world.buildings[path[4]] == nil)
    }

    @Test("A park line follows the credit rule for each new tile")
    func parkCredit() throws {
        var city = Simulation.clearing(technology: 2_000)
        let preview = try city.planRoute(.park, along: path)
        #expect(preview.segments.count == 1 && preview.obstruction == .creditRequired)
        try city.confirmRoute()
        #expect(city.treasury == -BuildingKind.park.price(at: 2_000))
    }

    @Test("A74 · A partial route stays paused and charges only the confirmed prefix")
    func partialRoute() throws {
        var city = Simulation.clearing()
        city.clock.selectSpeed(.slow)
        try city.build(.track, at: path[1])
        try city.build(.water, at: path[3])
        let before = city
        let preview = try city.planRoute(.track, along: path)
        #expect(preview.segments.map(\.position) == Array(path.prefix(3)))
        #expect(preview.cost == 2 && preview.reused == 1)
        #expect(preview.obstruction == .occupied(path[3]))
        city.advance(by: .seconds(60))
        #expect(city.day == 0 && city.clock.isPaused)
        #expect(city.world == before.world && city.treasury == before.treasury)
        try city.confirmRoute()
        #expect(city.treasury == before.treasury - 2)
        #expect(city.clock.speed == .slow && !city.clock.isPaused)
        #expect(city.world[path[3]].terrain == .water)
        #expect(city.world[path[4]].isClear)
        #expect(city.world[path[4]] == before.world[path[4]])
        city.advance(by: .seconds(1))
        #expect(city.day == 20)
    }

    @Test("A75 · A blocked start cannot commit and cancellation preserves manual pause")
    func blockedStart() throws {
        var city = Simulation.clearing()
        try city.build(.pottery, at: path[3])
        city.clock.pause()
        let before = city
        try city.planRoute(.track, along: path)
        city.cancelRoute()
        #expect(city == before)
        let blocked = try city.planRoute(.track, along: Array(path.suffix(2)))
        #expect(!blocked.canConfirm && blocked.blockedPosition == path[3])
        #expect(throws: ConstructionError.occupied(path[3])) { try city.confirmRoute() }
        city.cancelRoute()
        #expect(city == before)
    }

    @Test("A76 · Adjustments and changed prices need a fresh quote")
    func adjustment() throws {
        var city = Simulation.clearing(technology: 50_000)
        try city.build(.market, at: path[3])
        let before = city
        let blocked = try city.planRoute(.road, along: path)
        #expect(blocked.cost == 675)
        let detour = Array(path.prefix(3)) + [Position(3, 9), Position(4, 9), Position(5, 9)]
        let revised = try city.planRoute(.road, along: detour)
        #expect(revised.obstruction == nil && revised.cost == 1_350)
        city.cancelRoute()
        #expect(city == before)

        try city.planRoute(.road, along: path)
        city.technology = Technology(level: 60_000)
        #expect(throws: ConstructionError.previewChanged) { try city.confirmRoute() }
        #expect(city.routePreview?.cost == 750 && city.clock.isPaused)
        #expect(city.treasury == before.treasury && city.world == before.world)
        try city.confirmRoute()
        #expect(city.treasury == before.treasury - 750)
    }

    @Test("Overwriting transport pays demolition once even if the route doubles back")
    func overwrite() throws {
        var city = Simulation.clearing(technology: 50_000)
        try city.build(.track, at: path[0])
        let before = city.treasury
        let blocked = try city.planRoute(.road, along: path)
        #expect(!blocked.canConfirm)
        let plan = try city.planRoute(.road, along: [path[0], path[1], path[0]], overwrite: true)
        #expect(plan.cost == 460 && plan.replacements == 1 && plan.reused == 1)
        try city.confirmRoute()
        #expect(city.treasury == before - 460)
        #expect(city.world.buildings.count == 2)
    }
}
