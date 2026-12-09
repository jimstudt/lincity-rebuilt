import Foundation
import Testing

@testable import CitySimulation

struct SnapshotTests {
    @Test("A96 · Older overfilled transport saves preserve their excess for later loading")
    func legacyTransportOverflow() throws {
        struct Envelope: Encodable {
            let format = SimulationSnapshot.format
            let schemaVersion = SimulationSnapshot.schemaVersion
            let rulesVersion: Int
            let simulation: Simulation
        }

        var city = Simulation.clearing()
        let track = Position(20, 20)
        try city.build(.track, at: track)
        city.world.buildings[track]?.inventory = Inventory(ore: 15_888, waste: 1_050)
        let previous = try JSONEncoder().encode(Envelope(rulesVersion: 1, simulation: city))
        let invalid = try JSONEncoder().encode(Envelope(rulesVersion: 2, simulation: city))
        #expect(throws: SnapshotError.self) { try JSONDecoder().decode(SimulationSnapshot.self, from: invalid) }

        var restored = try JSONDecoder().decode(SimulationSnapshot.self, from: previous).simulation
        #expect(restored.world.buildings[track]?.inventory == Inventory(ore: 4_096, waste: 1_024))
        #expect(restored.world.buildings[track]?.transportBacklog == Inventory(ore: 11_792, waste: 26))
        restored.world.buildings[track]?.inventory.ore -= 20
        restored.world.buildings[track]?.inventory.waste -= 50
        restored.updateTransport(at: track)
        #expect(restored.world.buildings[track]?.inventory == Inventory(ore: 4_096, waste: 1_000))
        #expect(restored.world.buildings[track]?.transportBacklog == Inventory(ore: 11_772))
        #expect(try restored.roundTrip() == restored)
    }

    @Test("Version checks run before any city payload is decoded")
    func versions() throws {
        let header: [String: Any] = [
            "format": SimulationSnapshot.format,
            "schemaVersion": SimulationSnapshot.schemaVersion,
            "rulesVersion": SimulationSnapshot.rulesVersion,
        ]
        for (field, value, error) in [
            ("format", "other" as Any, SnapshotError.unrecognizedFormat),
            ("schemaVersion", 2, .unsupportedSchema(2)),
            ("schemaVersion", 0, .unsupportedSchema(0)),
            ("rulesVersion", 99, .unsupportedRules(99)),
        ] {
            var invalid = header
            invalid[field] = value
            let data = try JSONSerialization.data(withJSONObject: invalid)
            #expect(throws: error) { try JSONDecoder().decode(SimulationSnapshot.self, from: data) }
        }
    }

    @Test("A30 · Truncated, malformed and unsupported snapshots leave the active city intact")
    func malformedData() throws {
        var active = Simulation(seed: 123, start: .village)
        active.step()
        let original = active
        let valid = try JSONEncoder().encode(SimulationSnapshot(active))
        let document = try #require(JSONSerialization.jsonObject(with: valid) as? [String: Any])
        let payload = try #require(document["simulation"] as? [String: Any])

        func changed(_ edit: (inout [String: Any]) throws -> Void) throws -> Data {
            var city = payload
            try edit(&city)
            var result = document
            result["simulation"] = city
            return try JSONSerialization.data(withJSONObject: result)
        }

        let shortMap = try changed { city in
            var world = try #require(city["world"] as? [String: Any])
            var cells = try #require(world["cells"] as? [Any])
            cells.removeLast()
            world["cells"] = cells
            city["world"] = world
        }
        let unknownTerrain = try changed { city in
            var world = try #require(city["world"] as? [String: Any])
            var cells = try #require(world["cells"] as? [[String: Any]])
            cells[0]["terrain"] = ["unknown": [String: Int]()]
            world["cells"] = cells
            city["world"] = world
        }
        let badOrder = try changed { $0["visitOrder"] = ["rows": [1, 1], "columns": [0]] }
        let unknownGenerator = try changed { $0["random"] = ["unknown": ["state": 0]] }
        let badClock = try changed { $0["clock"] = ["speed": "warp"] }
        for data in [
            Data(valid.prefix(valid.count / 2)), shortMap, unknownTerrain, badOrder, unknownGenerator,
            badClock,
        ] {
            #expect(throws: (any Error).self) {
                active = try JSONDecoder().decode(SimulationSnapshot.self, from: data).simulation
            }
            #expect(active == original)
        }
        active.step()
        #expect(active.day == 2)
        let reopened = try JSONDecoder().decode(SimulationSnapshot.self, from: valid)
        #expect(reopened.simulation == original)
    }

    @Test("A30 · Semantic corruption is rejected on capture and on decode")
    func invalidState() throws {
        var city = Simulation.clearing(technology: 800_000, balance: 10_000_000)
        let market = Position(5, 5)
        let plant = Position(20, 20)
        let home = Position(35, 35)
        let pad = Position(50, 50)
        let tip = Position(70, 70)
        try city.build(.market, at: market)
        try city.build(.windmill, at: plant)
        try city.build(.residenceLL, at: home)
        try city.build(.rocketPad, at: pad)
        try city.build(.landfill, at: tip)
        city.ignite(at: Position(90, 90))
        _ = try SimulationSnapshot(city)

        let edits: [(inout Simulation) -> Void] = [
            { $0.world[Position(10, 10)].owner = Position(11, 11) },
            { $0.world[market.offset(1, 1)].owner = nil },
            { $0.world.markets.append(market) },
            { $0.world.providers[0] = Position(100, 20) },
            { $0.world[home].terrain = .water },
            { $0.world[tip.offset(3, 3)].wasLandfill = false },
            { $0.world.buildings[home]?.lastStarvationDay = 1 },
            { $0.world.buildings[market]?.inventory.food = -1 },
            { $0.world.buildings[market]?.exchange.insert(.waste) },
            { $0.world.buildings[pad]?.rocket?.progress = 101 },
            { $0.world.fires[Position(90, 90)]?.scaledGrace = .seconds(-1) },
            { $0.cursors.deposits[2] = 8 },
            { $0.power.grids[0].lines += 1 },
            { $0.power.grids[0].pendingGeneration += 1 },
            { $0.power.delivered[home] = 1 },
            { $0.populationPool = -1 },
            { $0.accounts.taxableJobs = Int.max },
            { $0.universityIntake = 101 },
            { $0.flights.consecutiveSuccesses = 1 },
            { $0.events.append(.fireStarted(day: 1, origin: home)) },
        ]
        for (index, edit) in edits.enumerated() {
            var invalid = city
            edit(&invalid)
            #expect(throws: SnapshotError.self, "Capture case \(index)") { try SimulationSnapshot(invalid) }
            // Encode the raw payload to exercise decoding independently of the capture guard.
            let data = try JSONEncoder().encode(invalid)
            #expect(throws: SnapshotError.self, "Decode case \(index)") {
                try JSONDecoder().decode(Simulation.self, from: data)
            }
        }
    }

    @Test("A48 and A70 · Manual pause, partial day and optional starvation dates survive restoration")
    func pausedEdits() throws {
        var city = Simulation.clearing()
        city.clock.selectSpeed(.slow)
        city.advance(by: .milliseconds(549))
        let first = Position(10, 10)
        let second = Position(20, 20)
        let third = Position(30, 30)
        for site in [first, second, third] { try city.build(.residenceLL, at: site) }
        city.world.buildings[second]?.lastStarvationDay = 0
        city.world.buildings[third]?.population = 37
        city.clock.pause()
        try city.bulldoze(at: third)
        let beforePreview = city
        try city.planRoute(.track, along: [Position(5, 5), Position(5, 6)])
        city.clock.suspend(for: .blockingDialog)
        let snapshot = try SimulationSnapshot(city)
        #expect(city.routePreview != nil)
        #expect(snapshot.simulation == beforePreview)
        var restored = try city.roundTrip()
        #expect(restored == beforePreview)
        #expect(restored.starvationBand(at: first) == .healthy)
        #expect(restored.starvationBand(at: second) == .recent)
        #expect(restored.world.buildings[third] == nil && restored.populationPool == 137)
        #expect(restored.treasury == -4_000 && restored.day == 10)
        restored.clock.resume()
        restored.advance(by: .milliseconds(1))
        #expect(restored.day == 11 && restored.clock.speed == .slow)
    }

    @Test("A snapshot is independent of future edits and supports binary property lists")
    func independentCapture() throws {
        var city = Simulation(seed: .max, start: .village)
        let snapshot = try SimulationSnapshot(city)
        city.surveyCoal()
        city.step()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(snapshot)
        let decoded = try PropertyListDecoder().decode(SimulationSnapshot.self, from: data)
        #expect(decoded == snapshot)
        #expect(decoded.simulation.day == 0 && !decoded.simulation.world.isSurveyed)
    }
}
