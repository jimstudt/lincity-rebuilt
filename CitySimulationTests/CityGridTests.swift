import Foundation
import Testing

@testable import CitySimulation

struct CityGridTests {
    @Test("Fixed grids preserve row boundaries and isolate mutations after a copy")
    func cells() throws {
        var grid = CityGrid(repeating: Cell())
        let end = Position(99, 0)
        let next = Position(0, 1)
        grid[end].ore = 17
        let snapshot = grid
        grid[end].ore = 18
        #expect(snapshot[end].ore == 17)
        #expect(grid[next] == Cell())
        #expect(CityGrid<Cell>.count == 10_000)
        for size in [9_999, 10_001] {
            let data = try JSONEncoder().encode(Array(repeating: 0, count: size))
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(CityGrid<Int>.self, from: data)
            }
        }
    }

    @Test("Removing an origin relocates the last record without changing its identity or old snapshots")
    func relocation() throws {
        let a = Position(1, 1)
        let b = Position(98, 98)
        let c = Position(2, 1)
        var grid = BuildingGrid()
        for point in [a, b, c] { grid[point] = Building(.track, at: point) }
        let snapshot = grid
        grid[a] = nil
        grid[stockAt: c].food = 42
        #expect(grid[c]?.inventory.food == 42)
        #expect(snapshot[c]?.inventory.food == 0)
        #expect(grid[a] == nil && grid.count == 2)
        #expect(grid[Position(-2, 99)] == nil)
        grid[a] = snapshot[a]
        grid[stockAt: c].food = 0
        #expect(grid == snapshot)

        let encoder = PropertyListEncoder()
        let decoder = PropertyListDecoder()
        let records = try decoder.decode([Position: Building].self, from: encoder.encode(grid))
        #expect(records[a] == snapshot[a] && records.count == 3)
        let restored = try decoder.decode(BuildingGrid.self, from: encoder.encode(records))
        #expect(restored == snapshot)
        let invalid = try encoder.encode([a: Building(.track, at: b)])
        #expect(throws: SnapshotError.self) { try decoder.decode(BuildingGrid.self, from: invalid) }
    }

    @Test("Sparse and dense traversal agree with the shuffled axes regardless of insertion order")
    func traversal() {
        var world = World()
        var order = VisitOrder()
        var random = SimulationRandom.splitMix64V1(state: 123)
        order.shuffle(using: &random)
        for i in (0..<105).reversed() {
            let point = Position(1 + i % 98, 1 + i / 98)
            world.install(Building(.track, at: point))
            if [99, 100, 105].contains(world.buildings.count) {
                let expected = order.rows.flatMap { y in
                    order.columns.map { Position($0, y) }.filter { world.buildings[$0] != nil }
                }
                #expect(order.orderedOrigins(in: world) == expected)
            }
        }
    }
}
