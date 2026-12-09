import Foundation
import Testing

@testable import CitySimulation

extension Simulation {
    static func clearing(technology: Int = 0, balance: Int = 0) -> Self {
        var city = Simulation(seed: 17)
        city.world = World()
        city.technology = Technology(level: technology)
        city.treasury = balance
        return city
    }
}

struct ConstructionTests {
    let site = Position(20, 20)

    @Test("Confirmed shanty removal ignites all four cells and fire removal respects the burn limit")
    func fireDemolition() throws {
        var city = Simulation.clearing()
        for point in site.square(side: 2) {
            city.world[point].terrain = .shanty(origin: site)
        }
        let secondary = Position(21, 21)
        let before = city
        #expect(throws: ConstructionError.confirmationRequired) { try city.bulldoze(at: secondary) }
        #expect(city == before)
        try city.bulldoze(at: secondary, confirmed: true)
        #expect(site.square(side: 2).allSatisfy { city.world[$0].terrain == .fire(days: 0) })
        try city.bulldoze(at: site)
        #expect(city.world[site].terrain == .burnt)
        city.world[secondary].terrain = .fire(days: 6_000)
        #expect(throws: ConstructionError.fireAlreadyEnded) { try city.bulldoze(at: secondary) }
        #expect(city.treasury == -101_000)
    }

    @Test("A stale building price cannot commit and a protected monument needs confirmation")
    func reconfirmation() throws {
        var city = Simulation.clearing()
        let plan = try city.preview(.monument, at: site)
        city.technology = Technology(level: 1_000)
        #expect(throws: ConstructionError.previewChanged) { try city.commit(plan) }
        #expect(city.world.buildings.isEmpty && city.treasury == 0)
        try city.build(.monument, at: site)
        #expect(throws: ConstructionError.confirmationRequired) { try city.bulldoze(at: site) }
        try city.bulldoze(at: site, confirmed: true)
        #expect(city.world.buildings.isEmpty && city.treasury == -1_010_250)
    }

    @Test("A12 · Road availability remembers the unlock threshold")
    func availability() throws {
        var city = Simulation.clearing()
        #expect(BuildingKind.allCases.count == 36)
        for (level, unlocked) in [(49_999, false), (50_000, true), (45_000, true), (44_999, false)] {
            city.technology = Technology(level: level)
            #expect(city.availableTools.contains(.road) == unlocked)
            if level == 50_000 { #expect(try city.preview(.road, at: site).cost == 225) }
        }
    }

    @Test("A92 · High-tech housing requires 300,000 technology and older saves retain their homes")
    func highTechHousing() throws {
        var city = Simulation.clearing()
        let standardHomes: [BuildingKind] = [.residenceLL, .residenceML, .residenceHL]
        let highTechHomes: [BuildingKind] = [.residenceLH, .residenceMH, .residenceHH]

        for kind in standardHomes { #expect(try city.preview(kind, at: site).kind == kind) }
        for kind in highTechHomes {
            #expect(throws: ConstructionError.locked(kind)) { try city.preview(kind, at: site) }
        }
        city.technology = Technology(level: 299_999)
        #expect(highTechHomes.allSatisfy { !city.availableTools.contains($0) })
        city.technology = Technology(level: 300_000)
        for kind in highTechHomes { #expect(try city.preview(kind, at: site).kind == kind) }
        try city.build(.residenceHH, at: site)
        city.technology = Technology(level: 299_999)
        #expect(highTechHomes.allSatisfy { !city.availableTools.contains($0) })

        let encoded = try JSONEncoder().encode(city)
        var olderSave = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let savedTools = try #require(olderSave["availableTools"] as? [String])
        olderSave["availableTools"] = savedTools + highTechHomes.map(\.rawValue)
        let restored = try JSONDecoder().decode(
            Simulation.self, from: JSONSerialization.data(withJSONObject: olderSave))
        #expect(restored.availableTools == city.availableTools)
        #expect(restored.world.building(at: site)?.kind == .residenceHH)
    }

    @Test("A13 · Overlap cannot register or charge twice")
    func market() throws {
        var city = Simulation.clearing()
        let purchase = try city.build(.market, at: site)
        #expect(purchase.footprint.count == 4)
        #expect(city.world.markets == [site])
        #expect(city.treasury == -100)
        for point in purchase.footprint {
            let market = try #require(city.world.building(at: point))
            #expect(market.origin == site)
            #expect(market.inventory.jobs == 2_000)
            #expect(market.exchange.count == 6)
        }
        let before = city
        #expect(throws: ConstructionError.occupied(Position(21, 21))) {
            try city.build(.market, at: Position(21, 21))
        }
        #expect(city == before)
    }

    @Test("A14 · A park needs a nonnegative balance before purchase")
    func credit() throws {
        var city = Simulation.clearing(technology: 2_000, balance: -1)
        #expect(throws: ConstructionError.creditRequired) { try city.build(.park, at: site) }
        #expect(city.treasury == -1)
        city.treasury = 0
        try city.build(.park, at: site)
        #expect(city.treasury == -1_050)
    }

    @Test("A15 · Demolishing through a secondary cell preserves land and returns occupants")
    func residence() throws {
        var city = Simulation.clearing(balance: 2_000)
        city.populationPool = 10
        var home = Building(.residenceML, at: site)
        home.population = 37
        city.world.install(home)
        for point in home.footprint {
            city.world[point].pollution = 31
            city.world[point].coal = 7
            city.world[point].ore = 28
            city.world[point].wasLandfill = true
        }
        let removal = try city.bulldoze(at: Position(22, 22))
        #expect(removal.footprint.count == 9)
        #expect(city.populationPool == 47)
        #expect(city.treasury == 1_000)
        for point in home.footprint {
            let cell = city.world[point]
            #expect(cell.isClear && cell.wasLandfill)
            #expect(cell.pollution == 31 && cell.coal == 7 && cell.ore == 28)
        }
    }

    @Test("A16 · All four port cells need river access")
    func port() throws {
        var city = Simulation.clearing(technology: 35_000)
        let gap = Position(24, 20)
        city.world[gap].terrain = .water
        for y in 21...23 { city.world[Position(24, y)].terrain = .river }
        #expect(throws: ConstructionError.missingRiver(gap)) { try city.build(.port, at: site) }
        #expect(city.treasury == 0)
        try city.build(.water, at: Position(25, 20))
        #expect(city.world[gap].terrain == .river)
        try city.build(.port, at: site)
        let port = try #require(city.world.building(at: site))
        #expect(port.imports.isEmpty && port.exports.isEmpty)
    }

    @Test("Bulldoze drags select matching tiles and reject a changed selection before charging")
    func bulldozeTrackRectangle() throws {
        var city = Simulation.clearing()
        let tracks = [site, Position(21, 20), Position(21, 21)]
        for point in tracks { city.world.install(Building(.track, at: point)) }
        let road = Position(20, 21)
        city.world.install(Building(.road, at: road))
        let line = try city.previewDemolition(from: site, through: Position(21, 20))
        #expect(line.cost == 20 && line.sites.count == 2)
        #expect(throws: ConstructionError.confirmationRequired) { try city.commit(line) }
        let oneMatch = try city.previewDemolition(from: site, through: road)
        #expect(oneMatch.sites.count == 1 && oneMatch.requiresConfirmation)
        let rectangle = try city.previewDemolition(from: Position(21, 21), through: site)
        #expect(rectangle.cost == 30 && rectangle.sites.count == 3)
        try city.bulldoze(at: Position(21, 20))
        let balance = city.treasury
        #expect(throws: ConstructionError.previewChanged) { try city.commit(rectangle) }
        #expect(city.treasury == balance)
        let current = try city.previewDemolition(from: Position(21, 21), through: site)
        try city.commit(current, confirmed: true)
        #expect(tracks.allSatisfy { city.world.building(at: $0) == nil })
        #expect(city.world.building(at: road)?.kind == .road)
        #expect(city.treasury == -30)
    }

    @Test("Bulldoze selections quote each multi-cell building once and confirm the combined fee")
    func bulldozeBuildingRectangle() throws {
        var city = Simulation.clearing()
        city.world.install(Building(.residenceLL, at: site))
        city.world.install(Building(.residenceLL, at: Position(23, 20)))
        let quote = try city.previewDemolition(from: Position(20, 21), through: Position(24, 22))
        #expect(quote.sites.count == 2)
        #expect(quote.cost == 2_000)
        #expect(throws: ConstructionError.confirmationRequired) { try city.commit(quote) }
        #expect(city.world.buildings.count == 2)
        #expect(city.treasury == 0)
        try city.commit(quote, confirmed: true)
        #expect(city.world.buildings.isEmpty)
        #expect(city.treasury == -2_000)
    }

    @Test("A17 · One unit in the final corner makes a mine viable")
    func mine() throws {
        var city = Simulation.clearing()
        for point in site.square(side: 4) { city.world[point].ore = 0 }
        city.world[site].ore = 999
        #expect(throws: ConstructionError.insufficientOre) { try city.preview(.oreMine, at: site) }
        #expect(throws: ConstructionError.insufficientOre) { try city.build(.oreMine, at: site) }
        #expect(city.treasury == 0)
        let corner = Position(23, 23)
        city.world[corner].ore = 1
        let plan = try city.preview(.oreMine, at: site)
        try city.commit(plan)
        #expect(city.treasury == -500)
        try city.bulldoze(at: corner, confirmed: true)
        #expect(city.world[corner].terrain == .water)
        #expect(city.world[site].isClear)
    }

    @Test("A18 · Providers and markets have independent limits")
    func capacity() throws {
        var city = Simulation.clearing(technology: 200_000)
        for index in 0..<512 {
            let point = Position(1 + index % 49 * 2, 1 + index / 49 * 2)
            try city.build(index.isMultiple(of: 2) ? .windmill : .substation, at: point)
        }
        let free = Position(50, 50)
        let before = city
        #expect(throws: ConstructionError.providerLimit) { try city.build(.windmill, at: free) }
        #expect(city == before)
        try city.build(.market, at: free)
        #expect(city.world.markets == [free])
        #expect(city.world.providers.count == 512)
    }

    @Test("A46 · Editing a paused city leaves the calendar and random stream alone")
    func pausedEdits() throws {
        var city = Simulation.clearing(balance: 2_000)
        for _ in 0..<98 { city.step() }
        city.clock.pause()
        let before = city
        try city.build(.market, at: site)
        let secondary = Position(21, 21)
        #expect(city.world.building(at: secondary)?.inventory.jobs == 2_000)
        #expect(city.treasury == 1_900)
        city.step()
        try city.bulldoze(at: secondary)
        #expect(city.world == before.world)
        #expect(city.random == before.random)
        #expect(city.day == 98 && city.treasury == 1_800)
    }

    @Test(
        "A50 · Former landfill blocks every footprint position", arguments: [BuildingKind.oreMine, .landfill])
    func formerLandfill(kind: BuildingKind) throws {
        var city = Simulation.clearing()
        for point in site.square(side: 4) {
            city.world[point].wasLandfill = true
            let before = city
            #expect(throws: ConstructionError.formerLandfill(point)) { try city.preview(kind, at: site) }
            #expect(throws: ConstructionError.formerLandfill(point)) { try city.build(kind, at: site) }
            #expect(city == before)
            city.world[point].wasLandfill = false
        }
        city.world[Position(24, 20)].wasLandfill = true
        try city.build(kind, at: site)
        for point in site.square(side: 4) {
            #expect(city.world[point].wasLandfill == (kind == .landfill))
            #expect(city.world[point].ore == 1_000)
        }
        if kind == .landfill {
            #expect(throws: ConstructionError.protectedLandfill) { try city.bulldoze(at: site) }
        }
    }

    @Test("A64 and A65 · Every cell of a footprint must fit inside the border")
    func boundary() throws {
        var city = Simulation.clearing()
        #expect(World.positions.count(where: \.isBuildable) == 9_604)
        for x in [1, 98] {
            for y in [1, 98] { try city.build(.track, at: Position(x, y)) }
        }
        for edge in [Position(0, 1), Position(1, 0), Position(99, 1), Position(1, 99)] {
            #expect(throws: ConstructionError.outsideInterior(edge)) { try city.build(.track, at: edge) }
        }
        city = .clearing()
        for invalid in [Position(96, 95), Position(95, 96)] {
            let before = city
            #expect(throws: ConstructionError.self) { try city.preview(.farm, at: invalid) }
            #expect(throws: ConstructionError.self) { try city.build(.farm, at: invalid) }
            #expect(city == before)
        }
        try city.build(.farm, at: Position(95, 95))
        #expect(city.world.building(at: Position(98, 98))?.kind == .farm)
    }
}
