/// The algorithm tag and current state travel together in a snapshot.
/// Changing the generator or sampling rules requires a new version.
enum SimulationRandom: Codable, Equatable, Sendable {
    case splitMix64V1(state: UInt64)

    mutating func next() -> UInt64 {
        switch self {
        case .splitMix64V1(let state):
            // SplitMix64 deliberately wraps each operation modulo 2^64.
            let nextState = state &+ 0x9E37_79B9_7F4A_7C15
            self = .splitMix64V1(state: nextState)
            var value = nextState
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    /// Reject the incomplete range of residues to keep each outcome equally likely.
    mutating func index(upperBound: Int) -> Int {
        precondition(upperBound > 0)
        let bound = UInt64(upperBound)
        let threshold = (0 &- bound) % bound
        var sample = next()
        while sample < threshold {
            sample = next()
        }
        return Int(sample % bound)
    }
}

struct VisitOrder: Codable, Equatable, Sendable {
    /// Both paths visit exactly the same shuffled row and column order.
    func orderedOrigins(in world: World, after current: Position? = nil) -> [Position] {
        // Dense cities can walk the compact index directly. Sparse sites and mid-day
        // fire spread use ranks so an empty world never pays for a full scan.
        if world.buildings.count >= Simulation.worldSide, world.shanties.isEmpty,
            world.fires.isEmpty, current == nil
        {
            var points: [Position] = []
            points.reserveCapacity(world.buildings.count)
            for y in rows {
                for x in columns {
                    let point = Position(x, y)
                    if world.buildings.contains(point) { points.append(point) }
                }
            }
            return points
        }
        var rankX = Array(repeating: 0, count: columns.count)
        var rankY = Array(repeating: 0, count: rows.count)
        for index in columns.indices {
            rankX[columns[index]] = index
            rankY[rows[index]] = index
        }
        func rank(_ point: Position) -> Int {
            rankY[point.y] * Simulation.worldSide + rankX[point.x]
        }
        var points = world.buildings.values.map(\.origin)
        points.append(contentsOf: world.shanties)
        points.append(contentsOf: world.fires.keys)
        if let current {
            let visited = rank(current)
            points.removeAll { rank($0) <= visited }
        }
        return points.sorted { rank($0) < rank($1) }
    }

    private(set) var columns = Array(0..<Simulation.worldSide)
    private(set) var rows = Array(0..<Simulation.worldSide)

    var isValid: Bool {
        let axis = Array(0..<Simulation.worldSide)
        return columns.sorted() == axis && rows.sorted() == axis
    }

    mutating func shuffle(using random: inout SimulationRandom) {
        // The reference makes four alternating column/row swaps, carrying
        // yesterday's permutations forward.
        for index in 0..<4 {
            columns.swapAt(index, random.index(upperBound: Simulation.worldSide))
            rows.swapAt(index, random.index(upperBound: Simulation.worldSide))
        }
    }
}
