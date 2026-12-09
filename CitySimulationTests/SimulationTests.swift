import Foundation
import Testing

@testable import CitySimulation

struct SimulationTests {
    #if DEBUG
    @Test("Testing technology advances through distinct milestones without stepping the city")
    func testingTechnology() {
        var city = Simulation(seed: 17)
        let thresholds = [1_000, 2_000, 3_000, 11_001, 12_000, 22_000, 22_001, 25_000, 30_000, 35_000,
                          50_000, 85_000, 110_000, 110_001, 150_000, 160_000, 170_000, 180_000, 200_000,
                          232_000, 300_000, 400_000, 450_000, 500_000, 750_000, 1_000_000]
        for level in thresholds {
            #expect(city.nextTestingTechnology == level)
            #expect(city.unlockNextTestingTechnology() == level)
            #expect(city.technology.level == level && city.technology.peak == level)
        }
        let finished = city
        #expect(city.nextTestingTechnology == nil)
        #expect(city.unlockNextTestingTechnology() == nil)
        #expect(city == finished && city.day == 0)
        #expect(city.availableTools == Set(BuildingKind.allCases))
    }
    #endif

    @Test("D08 · A paused snapshot resumes one millisecond before month close")
    func exactContinuation() throws {
        var city = Simulation(seed: .max, speed: .slow)
        try city.clock.setYearDuration(.seconds(30), for: .medium)
        city.advance(by: .milliseconds(4_949))
        #expect(city.day == 98)
        city.clock.pause()
        city.clock.suspend(for: .blockingDialog)
        let data = try JSONEncoder().encode(city)
        city.clock.endSuspension(for: .blockingDialog)

        var restored = try JSONDecoder().decode(Simulation.self, from: data)
        #expect(restored == city)
        restored.clock.resume()
        city.clock.resume()
        restored.advance(by: .milliseconds(1))
        city.advance(by: .milliseconds(1))
        #expect(restored.day == 99)
        #expect(restored == city)

        city.advance(by: .seconds(60))
        for _ in 0..<1_200 {
            restored.advance(by: .milliseconds(50))
        }
        #expect(restored.day == 1_299)
        #expect(restored == city)
    }

    @Test("A01 · Month close precedes the next month's first sample")
    func firstMonth() {
        var city = Simulation(seed: 0)
        for _ in 0..<98 { city.step() }
        #expect(city.day == 98)
        #expect(city.month.sampleCount == 98)
        #expect(city.technology.level == 0)

        city.step()
        #expect(city.day == 99)
        #expect(city.month.sampleCount == 99)
        #expect(city.technology.level == 2)
        #expect(city.technology.peak == 2)

        city.step()
        #expect(city.day == 100)
        #expect(city.month.sampleCount == 1)
        #expect(city.technology.level == 2)
    }

    @Test("A06 · Technology growth includes the threshold and truncates after loss")
    func technologyThreshold() {
        var atThreshold = Technology(level: 11_000)
        atThreshold.closeMonth(populationSum: 0)
        #expect(atThreshold.level == 11_002)
        #expect(atThreshold.peak == 11_002)

        var aboveThreshold = Technology(level: 11_001)
        aboveThreshold.closeMonth(populationSum: 0)
        #expect(aboveThreshold.level == 10_978)
        #expect(aboveThreshold.peak == 11_001)
    }

    @Test("Technology above full scale undergoes a second population-dependent loss")
    func excessTechnology() {
        var technology = Technology(level: 1_500_000)
        technology.closeMonth(populationSum: 3_600_000)
        // First loss: 6,000. Excess loss: 1,729.
        #expect(technology.level == 1_492_271)
    }

    @Test("The first year's last day closes the twelfth month")
    func yearBoundary() {
        var city = Simulation(seed: 0)
        for _ in 0..<1_199 { city.step() }
        #expect(city.month.sampleCount == 100)
        #expect(city.technology.level == 24)

        city.step()
        #expect(city.day == 1_200)
        #expect(city.month.sampleCount == 1)
        #expect(city.technology.level == 24)
    }

    @Test("D08 · Seed zero has a stable random sequence and alternating axis draws")
    func randomSequence() {
        var generator = SimulationRandom.splitMix64V1(state: 0)
        #expect(generator.next() == 0xE220_A839_7B1D_CDAF)
        #expect(generator.next() == 0x6E78_9E6A_A1B9_65F4)

        var city = Simulation(seed: 0)
        city.step()
        #expect(Array(city.visitOrder.columns.prefix(4)) == [35, 79, 47, 13])
        #expect(Array(city.visitOrder.rows.prefix(4)) == [0, 44, 90, 40])

        city.step()
        #expect(Array(city.visitOrder.columns.prefix(4)) == [99, 79, 83, 17])
        #expect(Array(city.visitOrder.rows.prefix(4)) == [2, 26, 31, 7])
        #expect(city.visitOrder.columns.sorted() == Array(0..<100))
        #expect(city.visitOrder.rows.sorted() == Array(0..<100))
    }
}
