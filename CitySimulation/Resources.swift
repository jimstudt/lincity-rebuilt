extension Inventory {
    public internal(set) subscript(resource: Commodity) -> Int {
        get {
            switch resource {
            case .food: food
            case .jobs: jobs
            case .coal: coal
            case .goods: goods
            case .ore: ore
            case .steel: steel
            case .waste: waste
            }
        }
        set {
            switch resource {
            case .food: food = newValue
            case .jobs: jobs = newValue
            case .coal: coal = newValue
            case .goods: goods = newValue
            case .ore: ore = newValue
            case .steel: steel = newValue
            case .waste: waste = newValue
            }
        }
    }
}

extension BuildingKind {
    public var capacity: Inventory? {
        switch self {
        case .track:
            Inventory(food: 2_048, jobs: 1_024, coal: 64, goods: 2_048, ore: 4_096, steel: 128, waste: 1_024)
        case .road:
            Inventory(
                food: 8_192, jobs: 5_120, coal: 512, goods: 10_240, ore: 16_384, steel: 512, waste: 5_120)
        case .rail:
            Inventory(
                food: 32_768, jobs: 25_600, coal: 4_096, goods: 51_200, ore: 65_536, steel: 2_048,
                waste: 25_600)
        case .market:
            Inventory(
                food: 262_144, jobs: 76_800, coal: 8_192, goods: 204_800, ore: 131_072, steel: 4_096,
                waste: 76_800)
        default: nil
        }
    }
}

/// Inputs for the annual accounts and consumption statistics.
public struct ResourceAccounts: Codable, Equatable, Sendable {
    public internal(set) var taxableCoal = 0
    public internal(set) var unemployment = 0
    public internal(set) var operating = OperatingCosts()
    public internal(set) var hasExtractedOrDumped = false
    public internal(set) var oreMade = 0
    public internal(set) var oreUsed = 0
    public internal(set) var coalMade = 0
    public internal(set) var goodsMade = 0
    public internal(set) var taxableJobs = 0
    public internal(set) var taxableGoods = 0
    public internal(set) var goodsUsed = 0
    public internal(set) var coalUsed = 0
    public internal(set) var transportCost = 0
    public internal(set) var exportTax = 0
    public internal(set) var importCost = 0
    public internal(set) var hasTraded = false
}

extension Position {
    public static let localRangeRadius = 9

    func isNear(_ other: Position) -> Bool {
        abs(x - other.x) <= Self.localRangeRadius && abs(y - other.y) <= Self.localRangeRadius
    }

    /// The cardinal edge cell for an index in `0..<(4 * side)`, starting on the north edge.
    public func perimeterPoint(_ index: Int, side: Int) -> Position {
        switch index / side {
        case 0: offset(index, -1)
        case 1: offset(side, index - side)
        case 2: offset(3 * side - 1 - index, side)
        default: offset(-1, 4 * side - 1 - index)
        }
    }
}

struct TransferCursors: Codable, Equatable, Sendable {
    var withdrawals: [Int: Int] = [:]
    var deposits: [Int: Int] = [:]
}

extension Simulation {
    /// Steel the forge could draw in one-unit batches from nearby markets and adjacent transport.
    public func blacksmithSteelAvailable(at origin: Position) -> Int {
        guard world.buildings[origin]?.kind == .blacksmith else { return 0 }
        let reserve = marketWithdrawalThreshold(for: .steel, amount: 1)
        let marketSteel = world.markets.reduce(0) { total, market in
            guard origin.isNear(market) else { return total }
            return total + max(0, world.buildings[stockAt: market].steel - reserve)
        }
        return marketSteel + adjacentTransportStock(.steel, at: origin, side: BuildingKind.blacksmith.rules.side)
    }

    /// Largest single labor request this site could fill from current stocks.
    public func jobsAvailable(at origin: Position) -> Int {
        guard let side = transferSide(at: origin) else { return 0 }
        let marketJobs = world.markets.reduce(0) { largest, market in
            guard origin.isNear(market) else { return largest }
            // A market must hold strictly more than floor(3 * requested / 2).
            let stock = world.buildings[stockAt: market].jobs
            return max(largest, (2 * stock - 1) / 3)
        }
        return max(marketJobs, adjacentTransportStock(.jobs, at: origin, side: side))
    }

    private func adjacentTransportStock(_ resource: Commodity, at origin: Position, side: Int) -> Int {
        (0..<(4 * side)).reduce(0) { total, index in
            let position = origin.perimeterPoint(index, side: side)
            guard let link = world.buildings[position], link.kind.isTransport else { return total }
            return total + link.inventory[resource]
        }
    }

    private func transferSide(at origin: Position) -> Int? {
        if world.shanties.contains(origin) { return 2 }
        return world.buildings[origin]?.kind.rules.side
    }

    private func marketWithdrawalThreshold(for resource: Commodity, amount: Int) -> Int {
        resource == .jobs ? 3 * amount / 2 : amount
    }

    @discardableResult
    mutating func withdraw(_ resource: Commodity, amount: Int, at origin: Position) -> Bool {
        guard amount >= 0 else { return false }
        let threshold = marketWithdrawalThreshold(for: resource, amount: amount)
        let market = world.markets.first {
            origin.isNear($0) && world.buildings[stockAt: $0][resource] > threshold
        }
        if let market {
            world.buildings[stockAt: market][resource] -= amount
        } else if !transfer(resource, amount: amount, at: origin, depositing: false) {
            return false
        }

        if resource == .jobs { accounts.taxableJobs += amount }
        if resource == .goods {
            accounts.taxableGoods += amount
            accounts.goodsUsed += amount
            if let market {
                world.buildings[stockAt: market].waste += amount / 3
            } else {
                _ = transfer(.waste, amount: amount / 3, at: origin, depositing: true)
            }
        }
        return true
    }

    @discardableResult
    mutating func deposit(_ resource: Commodity, amount: Int, at origin: Position) -> Bool {
        guard amount >= 0 else { return false }
        guard let limit = BuildingKind.market.capacity?[resource] else { return false }
        for market in world.markets where origin.isNear(market) {
            if world.buildings[stockAt: market][resource] < limit - amount {
                world.buildings[stockAt: market][resource] += amount
                return true
            }
        }
        return transfer(resource, amount: amount, at: origin, depositing: true)
    }

    /// Stage transfers until the whole request fits. Searches rotate independently by size and direction.
    private mutating func transfer(_ resource: Commodity, amount: Int, at origin: Position, depositing: Bool)
        -> Bool
    {
        guard let side = transferSide(at: origin) else { return false }
        let edgeCount = side * 4
        let start = (depositing ? cursors.deposits[side] : cursors.withdrawals[side]) ?? 0
        var remaining = amount
        var changes: [(Position, Int)] = []
        for offset in 0..<edgeCount {
            let index = (start + offset) % edgeCount
            let point = origin.perimeterPoint(index, side: side)
            guard let link = world.buildings[point], link.kind.isTransport,
                let limit = link.kind.capacity?[resource]
            else { continue }
            let stock = link.inventory[resource]
            let quantity = min(remaining, depositing ? limit - stock : stock)
            // Even an empty home probes for food and a place to offer work.
            guard quantity > 0 || (amount == 0 && quantity == 0) else { continue }
            changes.append((point, depositing ? quantity : -quantity))
            remaining -= quantity
            if remaining == 0 {
                for (position, delta) in changes { world.buildings[stockAt: position][resource] += delta }
                let next = (index + 1) % edgeCount
                if depositing { cursors.deposits[side] = next } else { cursors.withdrawals[side] = next }
                return true
            }
        }
        return false
    }
}
