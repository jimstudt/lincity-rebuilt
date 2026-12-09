/// A city advances only when its host supplies a step or an interval of play time.
public struct Simulation: Codable, Equatable, Sendable {
    public static let worldSide = 100
    public static let daysPerMonth = 100
    public static let daysPerYear = daysPerMonth * 12
    private static let randomFireTechnology = 22_001
    private static let shantyTechnology = 110_001

    #if DEBUG
    private static let testingTechnologyThresholds = Set(
        BuildingKind.allCases.map { $0.rules.unlock * 1_000 } + [
            Technology.passiveResearchLimit + 1,
            randomFireTechnology, shantyTechnology,
            BuildingKind.monumentResearchTechnologyLimit, BuildingKind.modernWindmillTechnology,
            Sustainability.minimumTechnology, Technology.fullScale,
        ]).sorted()
    #endif

    public var clock: SimulationClock
    public private(set) var day = 0
    private var scaledArtworkTime: Duration = .zero
    public var artworkTime: Duration { scaledArtworkTime / Self.daysPerYear }
    public private(set) var month = MonthlyStatistics()
    public internal(set) var technology = Technology() {
        didSet { refreshAvailability() }
    }
    public internal(set) var world: World
    public internal(set) var accounts = ResourceAccounts()
    public internal(set) var rates = TaxRates()
    public internal(set) var lastYear: AnnualReport?
    public internal(set) var population = PopulationStatistics()
    public internal(set) var sustainability = Sustainability()
    public internal(set) var flights = FlightStatistics()
    public internal(set) var events: [CityEvent] = []
    public internal(set) var universityIntake = 50
    public private(set) var history: [MonthlyStatistics] = []
    var daily = DailyStatistics()
    public internal(set) var power = PowerNetwork()
    public private(set) var powerOverlayActive = false
    var cursors = TransferCursors()
    public internal(set) var treasury = 0
    public internal(set) var populationPool = 100
    public private(set) var availableTools: Set<BuildingKind> = []
    public internal(set) var routePreview: RoutePreview?
    private(set) var generationRandom: SimulationRandom

    var random: SimulationRandom
    private(set) var visitOrder = VisitOrder()

    public init(seed: UInt64, speed: SimulationClock.Speed = .medium, start: CityStart = .bareBoard) {
        var generator = WorldGenerator(seed: seed)
        world = generator.generate(start)
        generationRandom = generator.random
        random = .splitMix64V1(state: seed)
        clock = SimulationClock(speed: speed)
        refreshAvailability()
    }

    private mutating func refreshAvailability() {
        availableTools = Set(
            BuildingKind.allCases.filter {
                $0.isAvailable(at: technology.level, previouslyAvailable: availableTools.contains($0))
            })
    }

    #if DEBUG
    public var nextTestingTechnology: Int? {
        Self.testingTechnologyThresholds.first { $0 > technology.level }
    }

    @discardableResult
    public mutating func unlockNextTestingTechnology() -> Int? {
        guard let next = nextTestingTechnology else { return nil }
        technology.addResearch(next - technology.level)
        return next
    }
    #endif

    /// Advances all complete days owed by the clock, retaining fractional progress.
    public mutating func advance(by elapsed: Duration) {
        guard !clock.isPaused, elapsed > .zero else { return }
        let previous = clock.scaledElapsed
        let days = clock.daysDue(after: elapsed)
        if days == 0 {
            elapseActiveTime(by: elapsed * Self.daysPerYear)
            return
        }
        let interval = clock.yearDuration(for: clock.speed)
        for index in 0..<days {
            elapseActiveTime(by: index == 0 ? interval - previous : interval)
            runDay()
        }
        elapseActiveTime(by: clock.scaledElapsed)
    }

    /// Runs exactly one game day when play is active, independent of pacing.
    public mutating func step() {
        guard !clock.isPaused else { return }
        elapseActiveTime(by: clock.yearDuration(for: clock.speed))
        runDay()
    }

    private mutating func elapseActiveTime(by scaledTime: Duration) {
        scaledArtworkTime += scaledTime
        elapseFireGrace(by: scaledTime)
    }

    private mutating func runDay() {
        day += 1
        let dayOfMonth = day % Self.daysPerMonth
        if dayOfMonth == 0 {
            month = MonthlyStatistics()
        }
        if day.isMultiple(of: Self.daysPerYear) { accounts = ResourceAccounts() }
        daily = DailyStatistics()

        power.settle(overlayActive: powerOverlayActive)
        visitOrder.shuffle(using: &random)
        updateBuildings()
        month.record(daily)
        if day.isMultiple(of: Self.daysPerYear) {
            assessSustainability()
            population.decayHistory()
            updateUniversityIntake()
        }
        if day % 2_400 == 9 && technology.level >= Self.randomFireTechnology {
            attemptIgnition(at: randomPosition())
        }
        if day % Self.coverageInterval == Self.coverageRefreshPhase { refreshCoverage() }
        if day % 500 == 85 && technology.level >= Self.shantyTechnology { updateShanties() }

        // Day zero is the initial state. The first month closes after 99 updates.
        if dayOfMonth == Self.daysPerMonth - 1 {
            let draw = populationPool > 100 ? random.index(upperBound: 1_000) : nil
            population.closeMonth(sum: month.populationSum, pool: &populationPool, draw: draw)
            accounts.operating.deaths += month.unnaturalDeaths * 500
            technology.closeMonth(populationSum: month.populationSum)
            if day % Self.daysPerYear == Self.daysPerYear - 1 { closeYear() }
            month.closingTreasury = treasury
            month.closingTechnology = technology.level
            month.closingPool = populationPool
            month.closingPopulation = world.housedPopulation + populationPool
            month.closingMarkets = world.marketStock
            history.append(month)
        }
        if day % 14 == 3 && world.pollutedCells > 0 { dispersePollution() }
    }

    public mutating func setPowerOverlay(mainMap: Bool, overview: Bool) {
        powerOverlayActive = mainMap || overview
    }

    private mutating func updateBuildings() {
        guard !world.buildings.isEmpty || !world.fires.isEmpty || !world.shanties.isEmpty else { return }
        var pending = visitOrder.orderedOrigins(in: world)[...]
        while let point = pending.popFirst() {
            let previousCount = world.fires.count
            updateSite(at: point)
            if world.fires.count > previousCount {
                // Spread replaces a single origin with individually burning cells.
                // Only those later in today's shuffled order can update today.
                pending = visitOrder.orderedOrigins(in: world, after: point)[...]
            }
        }
    }

    private mutating func updateSite(at point: Position) {
        switch world.buildings[point]?.kind {
        case .track, .road, .rail: updateTransport(at: point)
        case .market: updateMarket(at: point)
        case .port: updatePort(at: point)
        case .windmill, .solarPlant, .coalPlant: generatePower(at: point)
        case .residenceLL, .residenceML, .residenceHL, .residenceLH, .residenceMH, .residenceHH:
            updateResidence(at: point)
        case .farm: updateFarm(at: point)
        case .school, .university, .monument: updateEducation(at: point)
        case .fireStation, .healthCentre, .cricketPitch: updateService(at: point)
        case .coalMine, .oreMine: updateMine(at: point)
        case .commune: updateCommune(at: point)
        case .pottery, .mill, .blacksmith: updateWorkshop(at: point)
        case .lightIndustry, .heavyIndustry: updateIndustry(at: point)
        case .landfill, .recycling: updateWaste(at: point)
        case .park:
            if day.isMultiple(of: 2) && world[point].pollution > 10 { world[point].pollution -= 1 }
        case .rocketPad: updateRocket(at: point)
        case nil:
            if world.shanties.contains(point) {
                updateShanty(at: point)
            } else if world.fires[point] != nil {
                updateFire(at: point)
            }
        default: break
        }
    }
}

extension Simulation {
    // A route under consideration belongs to the current interaction.
    private enum CodingKeys: CodingKey {
        case day, month, technology, clock, random, visitOrder, scaledArtworkTime
        case generationRandom, world, treasury, populationPool, availableTools
        case accounts, power, powerOverlayActive, cursors
        case rates, lastYear, population, universityIntake, history, daily
        case sustainability, flights, events
    }

    public init(from decoder: any Decoder) throws {
        try self.init(from: decoder, allowsLegacyTransportOverflow: true)
    }

    init(from decoder: any Decoder, allowsLegacyTransportOverflow: Bool) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        world = try fields.decode(World.self, forKey: .world)
        sustainability = try fields.decode(Sustainability.self, forKey: .sustainability)
        flights = try fields.decode(FlightStatistics.self, forKey: .flights)
        events = try fields.decode([CityEvent].self, forKey: .events)
        accounts = try fields.decode(ResourceAccounts.self, forKey: .accounts)
        rates = try fields.decode(TaxRates.self, forKey: .rates)
        lastYear = try fields.decodeIfPresent(AnnualReport.self, forKey: .lastYear)
        population = try fields.decode(PopulationStatistics.self, forKey: .population)
        universityIntake = try fields.decode(Int.self, forKey: .universityIntake)
        history = try fields.decode([MonthlyStatistics].self, forKey: .history)
        daily = try fields.decode(DailyStatistics.self, forKey: .daily)
        power = try fields.decode(PowerNetwork.self, forKey: .power)
        powerOverlayActive = try fields.decode(Bool.self, forKey: .powerOverlayActive)
        cursors = try fields.decode(TransferCursors.self, forKey: .cursors)
        generationRandom = try fields.decode(SimulationRandom.self, forKey: .generationRandom)
        treasury = try fields.decode(Int.self, forKey: .treasury)
        populationPool = try fields.decode(Int.self, forKey: .populationPool)
        availableTools = try fields.decode(Set<BuildingKind>.self, forKey: .availableTools)
        day = try fields.decode(Int.self, forKey: .day)
        scaledArtworkTime = try fields.decodeIfPresent(Duration.self, forKey: .scaledArtworkTime) ?? .zero
        guard scaledArtworkTime >= .zero else {
            throw DecodingError.dataCorruptedError(
                forKey: .scaledArtworkTime, in: fields, debugDescription: "Invalid active artwork time")
        }
        month = try fields.decode(MonthlyStatistics.self, forKey: .month)
        technology = try fields.decode(Technology.self, forKey: .technology)
        clock = try fields.decode(SimulationClock.self, forKey: .clock)
        random = try fields.decode(SimulationRandom.self, forKey: .random)
        visitOrder = try fields.decode(VisitOrder.self, forKey: .visitOrder)
        // Older saves listed all housing tools regardless of technology.
        for kind in BuildingKind.highTechResidences {
            if kind.isAvailable(at: technology.level, previouslyAvailable: false) {
                availableTools.insert(kind)
            } else {
                availableTools.remove(kind)
            }
        }
        try validateSnapshot(allowsLegacyTransportOverflow: allowsLegacyTransportOverflow)
        if allowsLegacyTransportOverflow {
            for var building in world.buildings.values where building.kind.isTransport {
                guard let capacity = building.kind.capacity else { continue }
                building.stageExcessTransportStock(upTo: capacity)
                if building.transportBacklog != nil { world.buildings[building.origin] = building }
            }
        }
    }
}

public struct Technology: Codable, Equatable, Sendable {
    fileprivate static let passiveResearchLimit = 11_000
    fileprivate static let fullScale = 1_000_000
    public private(set) var level: Int
    public private(set) var peak: Int

    init(level: Int = 0) {
        self.level = level
        peak = level
    }

    mutating func recordTrade(imports: Int, exports: Int) {
        if imports > 0 { level += 1 }
        if exports > 0 { level += 1 }
        peak = max(peak, level)
    }

    mutating func addResearch(_ points: Int) {
        level += points
        peak = max(peak, level)
    }

    mutating func closeMonth(populationSum: Int) {
        if level <= Self.passiveResearchLimit {
            level += 2
        } else {
            let populationFactor = Double(populationSum) / Double(Simulation.daysPerMonth) / 120

            // Truncate the remaining balance after each loss, as in end_of_month_update.
            let loss = Double(level) / 500 * (1 + populationFactor / 300)
            level = Int(Double(level) - loss)
            if level > Self.fullScale {
                let excessLoss = Double(level - Self.fullScale) / 500 * (1 + populationFactor / 400)
                level = Int(Double(level) - excessLoss)
            }
        }
        peak = max(peak, level)
    }
}
