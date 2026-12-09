/// A fixed-size, row-major value. Copies share storage until the first write.
struct CityGrid<Element: Sendable & Equatable>: Sendable, Equatable {
    static var count: Int { Simulation.worldSide * Simulation.worldSide }
    private var storage: ContiguousArray<Element>

    init(repeating value: Element) {
        storage = ContiguousArray(repeating: value, count: Self.count)
    }

    subscript(_ point: Position) -> Element {
        _read {
            precondition(point.isOnMap)
            yield storage[point.y * Simulation.worldSide + point.x]
        }
        _modify {
            precondition(point.isOnMap)
            yield &storage[point.y * Simulation.worldSide + point.x]
        }
    }

    func count(where matches: (Element) -> Bool) -> Int {
        storage.count(where: matches)
    }
}

extension CityGrid: Codable where Element: Codable {
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let values = try container.decode([Element].self)
        guard values.count == Self.count else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Expected a 100×100 grid.")
        }
        storage = ContiguousArray(values)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Array(storage))
    }
}

/// A 20 KB origin index keeps empty ground cheap. Only occupied origins have a working
/// record. Slot numbers are private and may change whenever a building is removed.
public struct BuildingGrid: Sendable, Equatable, Codable {
    private var slots = CityGrid<Int16>(repeating: -1)
    public private(set) var values: [Building] = []
    public var count: Int { values.count }
    public var isEmpty: Bool { values.isEmpty }

    init() {}

    public internal(set) subscript(point: Position) -> Building? {
        get {
            guard point.isOnMap else { return nil }
            let slot = slots[point]
            return slot < 0 ? nil : values[Int(slot)]
        }
        set {
            let slot = Int(slots[point])
            if let building = newValue {
                precondition(building.origin == point)
                if slot >= 0 {
                    values[slot] = building
                } else {
                    slots[point] = Int16(values.count)
                    values.append(building)
                }
            } else if slot >= 0 {
                let last = values.removeLast()
                if slot < values.count {
                    values[slot] = last
                    slots[last.origin] = Int16(slot)
                }
                slots[point] = -1
            }
        }
    }

    /// Use only after resolving the building. Yield its inventory in place for stock transfers.
    subscript(stockAt point: Position) -> Inventory {
        _read { yield values[Int(slots[point])].inventory }
        _modify { yield &values[Int(slots[point])].inventory }
    }

    func contains(_ point: Position) -> Bool { slots[point] >= 0 }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count && lhs.values.allSatisfy { rhs[$0.origin] == $0 }
    }

    // Preserve the version-one dictionary encoding. Rebuild the index from validated
    // position/record pairs so neither storage order nor a slot number enters the game rules.
    public init(from decoder: any Decoder) throws {
        var entries = try decoder.unkeyedContainer()
        while !entries.isAtEnd {
            let point = try entries.decode(Position.self)
            let building = try entries.decode(Building.self)
            guard point.isBuildable, point == building.origin, !contains(point) else {
                throw SnapshotError.invalidState("Invalid or duplicate building origin.")
            }
            self[point] = building
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var entries = encoder.unkeyedContainer()
        for building in values {
            try entries.encode(building.origin)
            try entries.encode(building)
        }
    }
}
