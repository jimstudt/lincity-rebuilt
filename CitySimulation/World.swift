public struct Position: Hashable, Codable, Sendable {
    public let x: Int
    public let y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    public var isOnMap: Bool {
        let axis = 0..<Simulation.worldSide
        return axis.contains(x) && axis.contains(y)
    }

    public var isBuildable: Bool {
        let interior = 1..<(Simulation.worldSide - 1)
        return interior.contains(x) && interior.contains(y)
    }

    func offset(_ dx: Int, _ dy: Int) -> Self {
        Self(x + dx, y + dy)
    }

    var neighbors: [Self] {
        [offset(0, -1), offset(1, 0), offset(0, 1), offset(-1, 0)].filter(\.isOnMap)
    }

    func square(side: Int) -> [Self] {
        (0..<side).flatMap { row in (0..<side).map { column in offset(column, row) } }
    }
}

public struct Cell: Codable, Equatable, Sendable {
    public enum Terrain: Codable, Equatable, Sendable {
        case grass, water, river, burnt
        case shanty(origin: Position)
        case fire(days: Int)
    }

    public internal(set) var terrain: Terrain = .grass
    public internal(set) var owner: Position?
    public internal(set) var ore = 1_000
    var coal = 0
    public internal(set) var pollution = 0
    public internal(set) var wasLandfill = false
    public internal(set) var coverage: Coverage = []

    var isClear: Bool { terrain == .grass && owner == nil }
}

public enum Commodity: String, CaseIterable, Codable, Sendable {
    case food, jobs, coal, goods, ore, steel, waste

    public static let marketOptions = allCases.filter { $0 != .waste }
    public static let portOptions: [Self] = [.food, .coal, .ore, .goods, .steel]
}

public struct Inventory: Codable, Equatable, Sendable {
    public internal(set) var food = 0
    public internal(set) var jobs = 0
    public internal(set) var coal = 0
    public internal(set) var goods = 0
    public internal(set) var ore = 0
    public internal(set) var steel = 0
    public internal(set) var waste = 0
}

/// Only the origin owns working state. Each occupied cell points to that origin.
public struct Building: Codable, Equatable, Sendable {
    public let kind: BuildingKind
    public let origin: Position
    public let constructionTechnology: Int
    public internal(set) var population = 0
    public internal(set) var isFed = false
    public internal(set) var isEmployed = false
    /// Whether this residence got its first goods request on the most recent update.
    public internal(set) var hadHouseholdGoods: Bool?
    public internal(set) var lastStarvationDay: Int?
    public internal(set) var inventory = Inventory()
    /// Saved excess from before transport enforced tile capacity.
    var transportBacklog: Inventory?
    public internal(set) var exchange: Set<Commodity> = []
    public internal(set) var imports: Set<Commodity> = []
    public internal(set) var exports: Set<Commodity> = []
    public internal(set) var trade: PortTrade?
    public internal(set) var generation = 0
    public internal(set) var rocket: RocketPad?
    public internal(set) var isPowered = false
    public internal(set) var hadPower = false
    public internal(set) var employment = 0
    var birthModifier = 0
    var deathModifier = 0
    public internal(set) var activity = 0
    public internal(set) var previousActivity = 0
    /// Goods produced in the most recent light-industry batch, if recorded.
    public internal(set) var lastGoodsBatch: Int?
    /// Missing on older saves until the next month starts.
    var goodsBatches: GoodsBatchCounts?
    public internal(set) var previousGoodsBatches: GoodsBatchCounts?
    public internal(set) var lastSteelBatch: SteelBatch?
    var steelBatches: SteelBatchReport?
    public internal(set) var previousSteelBatches: SteelBatchReport?
    public internal(set) var technologyProduced = 0
    public internal(set) var inactiveMonths = 0
    public internal(set) var fullSince: Int?
    public internal(set) var remainingReserve: Int?
    var researchDelay = 0
    var closedDays = 0
    var potterySupplyShortage: Bool?
    var goodsSold = 0
    var workshopCycle = AnimationCycle()
    var windmillCycle: AnimationCycle?
    var coverageAnimationStarted: Duration?
    var communeShippedSteelOnDay40: Bool?
    var communeSteelOnly: Bool? // Saved by the earlier animation rule.
    public internal(set) var usesAlternateCommuneAnimation: Bool?

    static let potteryGoodsLimit = 165

    public var workshopAnimationFrame: Int {
        let stage = workshopCycle.stage
        guard kind == .pottery else { return stage }
        guard stage > 0, closedDays == 0, potterySupplyShortage != true else { return 0 }
        guard inventory.goods < Self.potteryGoodsLimit else { return 1 }
        // Keep the ten-stage pollution clock independent of the visible kiln.
        if previousActivity == Simulation.daysPerMonth { return 6 + (stage - 1) % 5 }
        return 2 + (stage - 1) % 4
    }
    public var windmillAnimationFrame: Int { windmillCycle?.stage ?? 0 }

    public var farmBonus: Int { kind == .farm ? 550 * constructionTechnology / 1_000_000 : 0 }

    /// Daily food output with power and a full crew.
    public var fullCrewPoweredFarmOutput: Int { kind == .farm ? 550 + farmBonus : 0 }

    public var footprint: [Position] { origin.square(side: kind.rules.side) }

    init(_ kind: BuildingKind, at origin: Position, technology: Int = 0) {
        self.kind = kind
        self.origin = origin
        constructionTechnology = technology
        if kind == .market {
            inventory.jobs = 2_000
            exchange = Set(Commodity.marketOptions)
        }
        if kind == .port { trade = PortTrade() }
        if kind == .rocketPad { rocket = RocketPad() }
        if kind == .lightIndustry { goodsBatches = GoodsBatchCounts() }
        if kind == .heavyIndustry { steelBatches = SteelBatchReport() }
    }
}

public struct World: Codable, Equatable, Sendable {
    public enum CoalBand: Sendable {
        case empty, low, high
    }

    public func coalBand(at position: Position) -> CoalBand? {
        guard let coal = surveyedCoal(at: position) else { return nil }
        switch coal {
        case 0: return .empty
        case 1..<5_000: return .low
        default: return .high
        }
    }

    public static let positions = Position(0, 0).square(side: Simulation.worldSide)

    private var cells = CityGrid(repeating: Cell())
    private(set) var pollutedCells = 0
    public private(set) var shanties: Set<Position> = []
    public internal(set) var fires: [Position: FireProgress] = [:]
    public internal(set) var buildings = BuildingGrid()
    public internal(set) var markets: [Position] = []
    public internal(set) var providers: [Position] = []
    public internal(set) var startingFocus = Position(50, 50)
    public internal(set) var isSurveyed = false

    public var hasActiveFire: Bool { fires.values.contains { $0.recoveryDays == nil } }

    public var marketStock: Inventory {
        var total = Inventory()
        for site in markets {
            guard let stock = buildings[site]?.inventory else { continue }
            for resource in Commodity.allCases { total[resource] += stock[resource] }
        }
        return total
    }

    public var housedPopulation: Int { buildings.values.reduce(0) { $0 + $1.population } }

    public var unfedPopulation: Int {
        buildings.values.reduce(0) { $0 + ($1.isFed ? 0 : $1.population) }
    }

    subscript(position: Position) -> Cell {
        get { cells[position] }
        set {
            let old = cells[position]
            cells[position] = newValue
            if (old.pollution > 0) != (newValue.pollution > 0) {
                pollutedCells += newValue.pollution > 0 ? 1 : -1
            }
            guard old.terrain != newValue.terrain else { return }
            if case .shanty(let origin) = old.terrain, origin == position { shanties.remove(origin) }
            switch newValue.terrain {
            case .fire:
                if case .fire = old.terrain { return }
                fires[position] = FireProgress()
            case .burnt:
                fires[position] = FireProgress(recovering: true)
            default:
                fires[position] = nil
                if case .shanty(let origin) = newValue.terrain, origin == position { shanties.insert(origin) }
            }
        }
    }

    public func cell(at position: Position) -> Cell? {
        position.isOnMap ? self[position] : nil
    }

    public func surveyedCoal(at position: Position) -> Int? {
        isSurveyed ? cell(at: position)?.coal : nil
    }

    public func building(at position: Position) -> Building? {
        guard let origin = cell(at: position)?.owner else { return nil }
        return buildings[origin]
    }

    /// Derive links from occupancy so an edit cannot leave stale connections.
    public func transportNeighbors(at position: Position) -> [Position] {
        guard buildings[position]?.kind.isTransport == true else { return [] }
        return position.neighbors.filter { buildings[$0]?.kind.isTransport == true }
    }

    mutating func install(_ building: Building) {
        let origin = building.origin
        buildings[origin] = building
        for position in building.footprint {
            self[position].owner = origin
            if building.kind == .landfill { self[position].wasLandfill = true }
        }
        if building.kind == .market { markets.append(origin) }
        if building.kind.isProvider { providers.append(origin) }
    }

    mutating func remove(_ building: Building) {
        buildings[building.origin] = nil
        if building.kind == .market { markets.removeAll { $0 == building.origin } }
        if building.kind.isProvider { providers.removeAll { $0 == building.origin } }
        for position in building.footprint {
            self[position].owner = nil
            if building.kind == .oreMine && self[position].ore < 500 {
                self[position].terrain = .water
            }
        }
    }

    /// Spread the original river flag through cardinally connected water.
    mutating func connectRivers() {
        var frontier = Self.positions.filter { self[$0].terrain == .river }
        while let position = frontier.popLast() {
            for neighbor in position.neighbors where self[neighbor].terrain == .water {
                self[neighbor].terrain = .river
                frontier.append(neighbor)
            }
        }
    }

    var hasValidOwnership: Bool {
        guard pollutedCells == cells.count(where: { $0.pollution > 0 }),
            fires.keys.allSatisfy(\.isOnMap), shanties.allSatisfy(\.isBuildable)
        else { return false }
        let marketSites = buildings.values.filter { $0.kind == .market }.map(\.origin)
        let providerSites = buildings.values.filter { $0.kind.isProvider }.map(\.origin)
        guard markets.count <= 512, providers.count <= 512,
            markets.count == marketSites.count, Set(markets) == Set(marketSites),
            providers.count == providerSites.count, Set(providers) == Set(providerSites)
        else { return false }
        for building in buildings.values {
            let origin = building.origin
            guard origin.isBuildable,
                building.footprint.allSatisfy({ $0.isBuildable && self[$0].owner == origin })
            else { return false }
        }
        for position in Self.positions {
            switch self[position].terrain {
            case .fire, .burnt:
                guard fires[position] != nil, self[position].owner == nil else { return false }
            default:
                guard fires[position] == nil else { return false }
            }
            if shanties.contains(position) != (self[position].terrain == .shanty(origin: position)) {
                return false
            }
            if case .shanty(let origin) = self[position].terrain {
                guard origin.isBuildable, origin.square(side: 2).contains(position),
                    origin.square(side: 2).allSatisfy({
                        $0.isBuildable && self[$0].terrain == .shanty(origin: origin)
                    })
                else { return false }
            }
            guard let origin = self[position].owner else { continue }
            guard buildings[origin]?.footprint.contains(position) == true else { return false }
        }
        return true
    }
}
