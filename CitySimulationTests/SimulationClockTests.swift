import Foundation
import Testing

@testable import CitySimulation

struct SimulationClockTests {
    @Test("Service animation survives a save and older saves initialize the artwork clock")
    func artworkContinuation() throws {
        var city = Simulation(seed: 42, speed: .slow)
        let point = Position(20, 20)
        var station = Building(.fireStation, at: point)
        station.inventory.jobs = 1_800
        station.inventory.goods = 600
        city.world.install(station)
        city.advance(by: .milliseconds(125))
        let beforeCoverage = try JSONEncoder().encode(SimulationSnapshot(city))
        let dayBeforeCoverage = city.day
        city.refreshCoverage()
        city.advance(by: .milliseconds(1_500))

        let data = try JSONEncoder().encode(SimulationSnapshot(city))
        var restored = try JSONDecoder().decode(SimulationSnapshot.self, from: data).simulation
        #expect(restored == city)
        #expect(restored.world.building(at: point)?.coverageAnimationFrame(at: restored.artworkTime) == 7)
        restored.clock.pause()
        restored.advance(by: .seconds(10))
        restored.clock.resume()
        restored.advance(by: .milliseconds(2_750))
        city.advance(by: .milliseconds(2_750))
        #expect(restored == city)
        #expect(restored.world.building(at: point)?.coverageAnimationFrame(at: restored.artworkTime) == 8)

        var legacy = try #require(JSONSerialization.jsonObject(with: beforeCoverage) as? [String: Any])
        var oldSimulation = try #require(legacy["simulation"] as? [String: Any])
        oldSimulation["scaledArtworkTime"] = nil
        legacy["simulation"] = oldSimulation
        let migrated = try JSONDecoder().decode(
            SimulationSnapshot.self, from: JSONSerialization.data(withJSONObject: legacy)).simulation
        #expect(migrated.day == dayBeforeCoverage)
        #expect(migrated.artworkTime == .zero)
        #expect(migrated.world.building(at: point)?.coverageAnimationFrame(at: migrated.artworkTime) == nil)
    }

    @Test(
        "A77 · Default speeds keep the same calendar across frame rates",
        arguments: [
            (SimulationClock.Speed.slow, 20, 60),
            (.medium, 60, 20),
            (.fast, 1_200, 1),
        ]
    )
    func defaultSpeeds(speed: SimulationClock.Speed, daysPerSecond: Int, secondsPerYear: Int) {
        var city = Simulation(seed: 42, speed: speed)
        city.advance(by: .seconds(1))
        #expect(city.day == daysPerSecond)
        city.advance(by: .seconds(secondsPerYear - 1))
        #expect(city.day == 1_200)

        var batched = Simulation(seed: 42, speed: speed)
        for _ in 0..<secondsPerYear {
            // Uneven frame times add up to one second without rounding.
            for _ in 0..<50 {
                batched.advance(by: .milliseconds(3))
                batched.advance(by: .milliseconds(17))
            }
        }
        #expect(batched == city)
    }

    @Test("A78 · A development override affects only the selected speed")
    func customPacing() throws {
        var city = Simulation(seed: 42, speed: .medium)
        try city.clock.setYearDuration(.seconds(30), for: .medium)
        #expect(city.clock.yearDuration(for: .slow) == .seconds(60))
        #expect(city.clock.yearDuration(for: .fast) == .seconds(1))

        city.advance(by: .seconds(15))
        #expect(city.day == 600)
        city.clock.pause()
        city.advance(by: .seconds(10))
        #expect(city.day == 600)
        city.clock.resume()
        city.advance(by: .seconds(15))
        #expect(city.day == 1_200)

        try city.clock.setYearDuration(nil, for: .medium)
        city.advance(by: .seconds(1))
        #expect(city.day == 1_260)
    }

    @Test("Invalid pacing leaves the clock unchanged", arguments: [Duration.zero, .seconds(-1)])
    func invalidDuration(duration: Duration) {
        var clock = SimulationClock()
        #expect(throws: SimulationClock.ConfigurationError.nonpositiveYearDuration) {
            try clock.setYearDuration(duration, for: .medium)
        }
        #expect(clock == SimulationClock())
    }

    @Test("D04 and D13 · Nested interruptions preserve manual pause and partial days")
    func nestedSuspensions() {
        var city = Simulation(seed: 7, speed: .slow)
        city.advance(by: .milliseconds(49))
        city.clock.pause()
        city.clock.suspend(for: .tradeConfiguration)
        city.clock.suspend(for: .blockingDialog)
        city.clock.suspend(for: .blockingDialog)
        city.clock.endSuspension(for: .blockingDialog)
        city.clock.endSuspension(for: .tradeConfiguration)
        city.clock.resume()
        #expect(city.clock.isPaused)

        let suspended = city
        city.step()
        city.advance(by: .seconds(60))
        #expect(city == suspended)

        city.clock.pause()
        city.clock.endSuspension(for: .blockingDialog)
        #expect(city.clock.isManuallyPaused)
        city.clock.resume()
        city.advance(by: .milliseconds(1))
        #expect(city.day == 1)
    }

    @Test("Selecting a speed preserves fractional progress and honors route planning")
    func speedChange() {
        var city = Simulation(seed: 7, speed: .slow)
        city.advance(by: .milliseconds(25))
        city.clock.suspend(for: .routePlanning)
        city.clock.pause()
        city.clock.selectSpeed(.fast)
        #expect(!city.clock.isManuallyPaused)
        #expect(city.clock.isPaused)
        city.clock.endSuspension(for: .routePlanning)
        city.advance(by: .microseconds(416))
        #expect(city.day == 0)
        city.advance(by: .microseconds(1))
        #expect(city.day == 1)
    }
}
