public enum CityStart: Sendable {
    case bareBoard
    case village
}

/// World generation consumes a separate stream, including every rejected site.
struct WorldGenerator {
    var random: SimulationRandom
    var attemptsPerTerrain = 90

    init(seed: UInt64) {
        random = .splitMix64V1(state: seed ^ 0x574F_524C_445F_5631)
    }

    mutating func generate(
        _ start: CityStart,
        terrain: (inout SimulationRandom) -> World = World.generateTerrain,
        candidate: (inout SimulationRandom) -> Position = villageCandidate
    ) -> World {
        precondition(attemptsPerTerrain > 0)
        while true {
            var world = terrain(&random)
            if start == .bareBoard { return world }

            for _ in 0..<attemptsPerTerrain {
                let site = candidate(&random)
                if world.canSettle(at: site) {
                    world.settle(at: site)
                    return world
                }
            }
        }
    }

    private static func villageCandidate(using random: inout SimulationRandom) -> Position {
        Position(random.index(upperBound: 75), random.index(upperBound: 75))
    }
}

extension World {
    fileprivate static func generateTerrain(using random: inout SimulationRandom) -> World {
        var world = World()
        for _ in 0..<20 {
            var point = Position(6 + random.index(upperBound: 88), 6 + random.index(upperBound: 90))
            var dx: Int
            var dy: Int
            repeat {
                dx = random.index(upperBound: 3) - 1
                dy = random.index(upperBound: 3) - 1
            } while dx == 0 && dy == 0
            for _ in 0..<5 {
                world[point].coal += random.index(upperBound: 10_000)
                point = point.offset(dx, dy)
            }
        }

        var mouth = Position(50, 99)
        let length = 6 + random.index(upperBound: 12)
        for row in 0...length {
            if row < length { mouth = mouth.offset(random.index(upperBound: 3) - 1, 0) }
            for dx in -1...1 { world[mouth.offset(dx, 0)].terrain = .river }
            if row < length { mouth = mouth.offset(0, -1) }
        }
        world.branch(from: mouth.offset(-1, 0), direction: -1, using: &random)
        world.branch(from: mouth.offset(1, 0), direction: 1, using: &random)
        return world
    }

    private mutating func branch(from start: Position, direction: Int, using random: inout SimulationRandom) {
        var point = start
        let length = 15 + random.index(upperBound: 55)
        for _ in 0..<length {
            let drift = random.index(upperBound: 3) - 1 + direction * random.index(upperBound: 3)
            point = point.offset(max(-1, min(1, drift)), 0)
            guard self[point.offset(2 * direction, 0)].isClear,
                self[point.offset(3 * direction, 0)].isClear
            else { return }

            if (6...94).contains(point.x) {
                self[point].terrain = .river
                self[point.offset(direction, 0)].terrain = .river
            }
            point = point.offset(0, -1)
            if point.y < 10 || !(5...95).contains(point.x) { return }
        }
        if point.y > 20 && (6...94).contains(point.x) {
            branch(from: point, direction: -1, using: &random)
            branch(from: point, direction: 1, using: &random)
        }
    }

    fileprivate func canSettle(at site: Position) -> Bool {
        // random_start uses a 21×21 water search and an 18×18 clearing within it.
        guard site.isOnMap, site.offset(22, 22).isOnMap else { return false }
        let nearby = site.offset(2, 2).square(side: 21)
        guard nearby.contains(where: { self[$0].terrain == .river || self[$0].terrain == .water })
        else { return false }
        return site.offset(4, 4).square(side: 18).allSatisfy { $0.isBuildable && self[$0].isClear }
    }

    fileprivate mutating func settle(at site: Position) {
        startingFocus = site.offset(12, 12)
        for x in [5, 17] { install(Building(.farm, at: site.offset(x, 5))) }
        for x in [9, 14] {
            var home = Building(.residenceML, at: site.offset(x, 6))
            home.population = 50
            home.isFed = true
            home.isEmployed = true
            install(home)
        }
        var first = Building(.market, at: site.offset(7, 9))
        first.inventory = Inventory(food: 2_000, jobs: 10_000, coal: 100, ore: 10_000)
        install(first)
        var second = Building(.market, at: site.offset(17, 9))
        second.inventory = Inventory(food: 2_000, jobs: 8_000)
        install(second)
        install(Building(.pottery, at: site.offset(9, 9)))

        for x in [6, 11, 16] {
            for y in [12, 17] { install(Building(.commune, at: site.offset(x, y))) }
        }
        for x in 5...18 { install(Building(.track, at: site.offset(x, 11))) }
        for x in 6...16 { install(Building(.track, at: site.offset(x, 16))) }
        for y in 12...17 {
            install(Building(.track, at: site.offset(5, y)))
            if y == 16 { continue }
            for x in [10, 15] { install(Building(.track, at: site.offset(x, y))) }
        }
    }
}
