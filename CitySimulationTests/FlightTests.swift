import Foundation
import Testing

@testable import CitySimulation

struct FlightTests {
    let pad = Position(45, 45)

    private func readyCity(pool: Int, homes: [Int] = []) -> Simulation {
        var city = Simulation.clearing(technology: 800_000)
        city.populationPool = pool
        city.flights = FlightStatistics(attempts: 5, consecutiveSuccesses: 5)
        var rocket = Building(.rocketPad, at: pad)
        rocket.rocket?.progress = 100
        city.world.install(rocket)
        for (index, people) in homes.enumerated() {
            var home = Building(.residenceHH, at: homeSite(index))
            home.population = people
            city.world.install(home)
        }
        return city
    }

    private func homeSite(_ index: Int) -> Position {
        Position(1 + index % 20 * 4, 1 + index / 20 * 4)
    }

    @Test("A63 · A paused launch repeats exactly after two snapshot restorations")
    func replay() throws {
        var city = readyCity(pool: 1, homes: [400, 400, 0, 400])
        city.technology = Technology(level: 1_000_000)
        city.clock.pause()
        var restored = city
        for _ in 0..<2 {
            restored = try restored.roundTrip()
            #expect(restored.world.building(at: pad)?.rocket?.stage == .ready)
        }
        #expect(restored == city)
        var expectedStream = city.random
        _ = expectedStream.index(upperBound: 1_000_000)
        _ = expectedStream.index(upperBound: 100)
        _ = expectedStream.index(upperBound: 3)
        let original = city.launch(at: pad)
        let replay = restored.launch(at: pad)
        #expect(original == .evacuation(passengers: 1_000) && replay == original)
        #expect(city.random == expectedStream)
        #expect(city == restored && city.clock.isPaused)
    }

    @Test("A11 · Flight six evacuates from the pool and a failed launch starts incidents")
    func launch() throws {
        var city = readyCity(pool: 1_200)
        var failed = city
        let generator = city.random
        let outcome = city.resolveLaunch(at: pad.offset(3, 3), technologyDraw: 0, reliabilityDraw: 0)
        #expect(outcome == .evacuation(passengers: 1_000))
        #expect(city.populationPool == 200 && city.flights.evacuated == 1_000)
        #expect(city.random == generator)
        #expect(city.world.buildings[pad]?.rocket?.stage == .flown)
        let after = city
        let duplicate = city.launch(at: pad)
        #expect(duplicate == nil && city == after)

        let failure = failed.resolveLaunch(at: pad, technologyDraw: 900_000)
        #expect(failure == .failed)
        #expect(failed.flights.attempts == 6 && failed.flights.consecutiveSuccesses == 0)
        #expect(failed.flights.evacuated == 0 && failed.populationPool == 1_200)
        #expect(failed.world.buildings[pad]?.rocket?.stage == .flown)
        #expect(failed.events.first == .launchResult(day: 0, origin: pad, outcome: .failed))
        #expect(!failed.world.fires.isEmpty)
        #expect(pad.square(side: 4).allSatisfy { failed.world.fires[$0] == nil })
    }

    @Test("A57 · Stop partway through pass nine without using the pool")
    func capacity() {
        var city = readyCity(pool: 50, homes: Array(repeating: 10, count: 120))
        let outcome = city.resolveLaunch(at: pad, technologyDraw: 0, reliabilityDraw: 0, startingIndex: 0)
        #expect(outcome == .evacuation(passengers: 1_000))
        #expect(city.world.housedPopulation == 200 && city.populationPool == 50)
        for index in 0..<120 {
            #expect(city.world.buildings[homeSite(index)]?.population == (index < 40 ? 1 : 2))
        }
        #expect(city.events.count == 1)
        city.step()
        #expect(city.day == 1)
    }

    @Test("A58 · Successive flights wrap from F and B and skip empty residences")
    func rotation() {
        var city = readyCity(pool: 0, homes: [400, 400, 400, 400, 400, 400, 0])
        let first = city.resolveLaunch(at: pad, technologyDraw: 0, reliabilityDraw: 0, startingIndex: 5)
        #expect(first == .evacuation(passengers: 1_000))
        #expect(
            (0..<7).compactMap { city.world.buildings[homeSite($0)]?.population } == [
                233, 233, 233, 234, 234, 233, 0,
            ])
        let next = Position(60, 60)
        city.world.install(Building(.rocketPad, at: next))
        city.world.buildings[next]?.rocket?.progress = 100
        let second = city.resolveLaunch(at: next, technologyDraw: 0, reliabilityDraw: 0, startingIndex: 1)
        #expect(second == first)
        #expect(
            (0..<7).compactMap { city.world.buildings[homeSite($0)]?.population } == [
                67, 66, 66, 67, 67, 67, 0,
            ])
        #expect(city.flights.evacuated == 2_000)
    }

    @Test(
        "A59 and A60 · Completion depends on the actual remaining population",
        arguments: [(750, 90), (900, 100), (900, 101)])
    func finalFlight(housed: Int, pool: Int) {
        var city = readyCity(pool: pool, homes: [300, 300, housed - 600])
        let outcome = city.resolveLaunch(at: pad, technologyDraw: 0, reliabilityDraw: 0)
        let passengers = min(1_000, housed + pool)
        #expect(outcome == .evacuation(passengers: passengers))
        #expect(city.flights.evacuated == passengers)
        #expect(city.world.housedPopulation == 0 && city.populationPool == housed + pool - passengers)
        let completion = CityEvent.evacuationComplete(day: 0, total: passengers)
        #expect(city.events.contains(completion) == (pool <= 100))
    }

    @Test("Construction requests one decision, survives deferral and requires explicit launch")
    func construction() throws {
        var city = Simulation.clearing(technology: 800_000)
        try city.build(.rocketPad, at: pad)
        let invalid = city.launch(at: pad)
        #expect(invalid == nil && city.flights.attempts == 0)
        for progress in 1...100 {
            city.world.buildings[pad]?.inventory = Inventory(jobs: 10_000, goods: 500_000, steel: 12_000)
            city.step()
            #expect(city.world.buildings[pad]?.rocket?.progress == progress)
        }
        #expect(city.events == [.launchReady(day: 100, origin: pad)])
        #expect(city.accounts.operating.rocketPads == 20_000)
        #expect(city.accounts.goodsUsed == 50_000_000)
        let data = try JSONEncoder().encode(city)
        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        restored.step()
        #expect(restored.events == city.events)
        let outcome = restored.resolveLaunch(
            at: pad, technologyDraw: restored.technology.level, reliabilityDraw: 40)
        #expect(outcome == .unmanned)
        #expect(restored.flights.consecutiveSuccesses == 1 && restored.flights.evacuated == 0)
        let cost = restored.accounts.operating.rocketPads
        restored.step()
        #expect(restored.accounts.operating.rocketPads == cost)
        let failure = city.resolveLaunch(at: pad, technologyDraw: 0, reliabilityDraw: 41)
        #expect(failure == .failed)
    }
}
