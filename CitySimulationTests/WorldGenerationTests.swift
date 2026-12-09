import Foundation
import Testing

@testable import CitySimulation

struct WorldGenerationTests {
    @Test("A27 · Both starts share terrain rules and only the village has buildings")
    func starts() throws {
        let bare = Simulation(seed: 123)
        var village = Simulation(seed: 123, start: .village)
        for city in [bare, village] {
            #expect(World.positions.count == 10_000)
            #expect(
                World.positions.allSatisfy { city.world[$0].ore == 1_000 && city.world[$0].pollution == 0 })
            #expect(World.positions.contains { city.world[$0].coal > 0 })
            #expect(World.positions.contains { $0.y == 99 && city.world[$0].terrain == .river })
            #expect(!city.world.isSurveyed)
            #expect(city.treasury == 0 && city.populationPool == 100)
            #expect(city.day == 0 && city.technology.level == 0)
            #expect(city.world.hasValidOwnership)
        }
        #expect(bare.world.buildings.isEmpty)
        #expect(bare.world.startingFocus == Position(50, 50))
        try verifyVillage(village.world)
        village.step()
        #expect(village.month.populationSum == 100)
        let deposit = try #require(World.positions.first { village.world[$0].coal > 0 })
        #expect(village.world.surveyedCoal(at: deposit) == nil)
        village.surveyCoal()
        #expect(village.world.surveyedCoal(at: deposit) == village.world[deposit].coal)
        village.surveyCoal()
        #expect(village.world.isSurveyed && village.treasury == -1_000_000)
    }

    private func verifyVillage(_ world: World) throws {
        let groups = Dictionary(grouping: world.buildings.values, by: \.kind)
        #expect(groups[.farm]?.count == 2)
        #expect(groups[.commune]?.count == 6)
        #expect(groups[.pottery]?.count == 1)
        #expect(groups[.track]?.count == 41)
        #expect(groups[.residenceML]?.count == 2)
        #expect(world.housedPopulation == 100)
        for home in groups[.residenceML] ?? [] {
            #expect(home.population == 50 && home.isFed && home.isEmployed)
        }
        try #require(world.markets.count == 2)
        let first = world.buildings[world.markets[0]]
        let second = world.buildings[world.markets[1]]
        #expect(first?.inventory == Inventory(food: 2_000, jobs: 10_000, coal: 100, ore: 10_000))
        #expect(second?.inventory == Inventory(food: 2_000, jobs: 8_000))
        #expect(world.hasValidOwnership)
    }

    @Test("A66 · The final candidate counts and bare boards skip the search")
    func finalCandidate() throws {
        var generator = WorldGenerator(seed: 5)
        let limit = generator.attemptsPerTerrain
        #expect(limit == 90)
        var attempts = 0
        var terrains = 0
        let terrain: (inout SimulationRandom) -> World = { _ in
            terrains += 1
            var world = World()
            world[Position(2, 2)].terrain = .river
            return world
        }
        let candidate: (inout SimulationRandom) -> Position = { _ in
            attempts += 1
            return attempts < limit ? Position(99, 99) : Position(0, 0)
        }
        let village = generator.generate(.village, terrain: terrain, candidate: candidate)
        #expect(terrains == 1 && attempts == 90)
        try verifyVillage(village)
        let bare = generator.generate(.bareBoard, terrain: terrain, candidate: candidate)
        #expect(terrains == 2 && attempts == 90)
        #expect(bare.buildings.isEmpty)
    }

    @Test("A67 · Waterless and obstructed sites consume attempts and retries keep the stream")
    func regeneration() throws {
        var generator = WorldGenerator(seed: 9)
        generator.attemptsPerTerrain = 2
        var expected = generator.random
        var terrains = 0
        var attempts = 0
        let village = generator.generate(
            .village,
            terrain: { random in
                terrains += 1
                _ = random.next()
                var world = World()
                if terrains == 1 {
                    world[Position(10, 10)].terrain = .river
                    world[Position(0, 0)].coal = 500
                    world.install(Building(.market, at: Position(60, 60)))
                } else {
                    world[Position(2, 2)].terrain = .river
                }
                return world
            },
            candidate: { random in
                attempts += 1
                _ = random.next()
                return attempts == 1 ? Position(30, 30) : Position(0, 0)
            }
        )
        for _ in 0..<5 { _ = expected.next() }
        #expect(generator.random == expected)
        #expect(terrains == 2 && attempts == 3)
        #expect(village[Position(0, 0)].coal == 0)
        try verifyVillage(village)
    }

    @Test("D08 · Generated and edited cities replay through a snapshot")
    func replay() throws {
        var city = Simulation(seed: 89, start: .village)
        #expect(city == Simulation(seed: 89, start: .village))
        city.technology = Technology(level: 50_000)
        city.technology = Technology(level: 45_000)
        try city.build(.landfill, at: Position(1, 1))
        try city.build(.road, at: Position(5, 1))
        city.advance(by: .seconds(1))
        let data = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        #expect(restored == city)
        #expect(restored.availableTools.contains(.road))
        city.advance(by: .seconds(20))
        for _ in 0..<1_200 { restored.step() }
        #expect(restored == city)
    }
}
