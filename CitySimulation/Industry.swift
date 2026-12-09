public enum GoodsBatch: Int, CaseIterable, Sendable, Codable {
    case oreOnly = 225
    case steel = 450
    case power = 900
    case steelAndPower = 1_800
}

public struct GoodsBatchCounts: Codable, Equatable, Sendable {
    private var counts: [GoodsBatch: Int] = [:]

    public subscript(batch: GoodsBatch) -> Int { counts[batch, default: 0] }

    mutating func record(goods: Int) {
        if let batch = GoodsBatch(rawValue: goods) { counts[batch, default: 0] += 1 }
    }

    var isValid: Bool {
        counts.values.allSatisfy { (1...Simulation.daysPerMonth).contains($0) }
            && counts.values.reduce(0, +) <= Simulation.daysPerMonth
    }
}

public enum SteelBatchFuel: String, CaseIterable, Codable, Sendable {
    case grid, coal, unfueled

    var maximumSteel: Int { self == .unfueled ? 7 : 36 }
}

public struct SteelBatch: Codable, Equatable, Sendable {
    public let fuel: SteelBatchFuel
    public let steel: Int

    var isValid: Bool { (1...fuel.maximumSteel).contains(steel) }
}

public struct SteelBatchTotals: Codable, Equatable, Sendable {
    public internal(set) var batches = 0
    public internal(set) var steel = 0
}

public struct SteelBatchReport: Codable, Equatable, Sendable {
    private var totals: [SteelBatchFuel: SteelBatchTotals] = [:]

    public subscript(fuel: SteelBatchFuel) -> SteelBatchTotals { totals[fuel, default: SteelBatchTotals()] }

    mutating func record(_ batch: SteelBatch) {
        var total = self[batch.fuel]
        total.batches += 1
        total.steel += batch.steel
        totals[batch.fuel] = total
    }

    var isValid: Bool {
        totals.allSatisfy { fuel, total in
            (1...Simulation.daysPerMonth).contains(total.batches)
                && (total.batches...(total.batches * fuel.maximumSteel)).contains(total.steel)
        } && totals.values.reduce(0) { $0 + $1.batches } <= Simulation.daysPerMonth
    }
}

extension Building {
    /// Adjacent positions where this building can exchange cargo with transport.
    public var transportLoadingPositions: [Position] {
        kind.transportLoadingPositions(at: origin)
    }
}

extension BuildingKind {
    /// Cargo loading cells for a building of this kind at the given origin.
    public func transportLoadingPositions(at origin: Position) -> [Position] {
        switch self {
        case .coalPlant:
            [origin.offset(-1, 1), origin.offset(1, -1)]
        case .coalMine, .oreMine, .landfill, .recycling, .lightIndustry, .heavyIndustry, .port:
            [origin.offset(-1, 0), origin.offset(0, -1)]
        default:
            []
        }
    }
}

extension Simulation {
    func loadingSites(for building: Building) -> [Position] {
        building.transportLoadingPositions.filter { world.buildings[$0]?.kind.isTransport == true }
    }

    /// These producers only ship when they can fill the receiving cell completely.
    mutating func loadOutput(_ resource: Commodity, from plant: inout Building, jobs: Int = 0) {
        var sites = loadingSites(for: plant)
        if jobs == 0 {
            sites.reverse()
        } else if plant.kind == .coalMine || plant.kind == .recycling {
            // Rail gets first claim, followed by road and then track.
            let priority: [BuildingKind] = [.rail, .road, .track]
            sites = priority.flatMap { kind in sites.filter { world.buildings[$0]?.kind == kind } }
        }
        for site in sites {
            guard let link = world.buildings[site], let capacity = link.kind.capacity else { continue }
            let needed = capacity[resource] - link.inventory[resource]
            guard needed > 0, plant.inventory[resource] >= needed else { continue }
            if jobs > 0 && !withdraw(.jobs, amount: jobs, at: plant.origin) { continue }
            plant.inventory[resource] -= needed
            world.buildings[site]?.inventory[resource] = capacity[resource]
        }
    }

    mutating func updateIndustry(at point: Position) {
        guard var plant = world.buildings[point] else { return }
        if plant.kind == .lightIndustry {
            if day.isMultiple(of: Self.daysPerMonth), plant.goodsBatches == nil {
                plant.goodsBatches = GoodsBatchCounts()
            }
            makeGoods(in: &plant)
        } else {
            if day.isMultiple(of: Self.daysPerMonth), plant.steelBatches == nil {
                plant.steelBatches = SteelBatchReport()
            }
            makeSteel(in: &plant)
        }
        if day % Self.daysPerMonth == Self.daysPerMonth - 1 {
            plant.previousActivity = plant.activity / (plant.kind == .lightIndustry ? 1_800 : 36)
            plant.activity = 0
            if plant.kind == .lightIndustry {
                plant.previousGoodsBatches = plant.goodsBatches
                plant.goodsBatches = GoodsBatchCounts()
            } else {
                plant.previousSteelBatches = plant.steelBatches
                plant.steelBatches = SteelBatchReport()
            }
        }
        world.buildings[point] = plant
    }

    private mutating func makeGoods(in plant: inout Building) {
        let point = plant.origin
        if plant.inventory.jobs < 380 {
            if withdraw(.jobs, amount: 120, at: point) {
                plant.inventory.jobs += 120
            } else if withdraw(.jobs, amount: 12, at: point) {
                plant.inventory.jobs += 12
            }
        }
        guard plant.inventory.jobs >= 35 else { return }
        let sites = loadingSites(for: plant)
        for (resource, limit, batch, jobs) in [(Commodity.ore, 20_000, 600, 1), (.steel, 2_000, 60, 4)] {
            for site in sites where plant.inventory[resource] < limit - batch {
                guard let stock = world.buildings[site]?.inventory[resource], stock > 0 else { continue }
                let loaded = min(stock, batch)
                world.buildings[site]?.inventory[resource] -= loaded
                plant.inventory[resource] += loaded
                plant.inventory.jobs -= jobs
            }
        }
        if plant.inventory.goods < 63_200 && plant.inventory.ore >= 125 {
            var goods = 225
            plant.inventory.ore -= 125
            accounts.oreUsed += 125
            plant.inventory.jobs -= 30
            world[point].pollution += 10
            if plant.inventory.steel >= 12 {
                plant.inventory.steel -= 12
                goods *= 2
            }
            plant.isPowered =
                plant.inventory.ore >= 125 && requestPower(goods * 10, at: point, excludingWindmills: true)
            if plant.isPowered {
                goods *= 4
                plant.inventory.ore -= 125
                accounts.oreUsed += 125
            }
            plant.activity += goods
            plant.inventory.goods += goods
            plant.lastGoodsBatch = goods
            plant.goodsBatches?.record(goods: goods)
            accounts.goodsMade += goods
        }
        loadOutput(.goods, from: &plant)
    }

    private mutating func makeSteel(in plant: inout Building) {
        let point = plant.origin
        let sites = loadingSites(for: plant)
        for resource in [Commodity.ore, .coal] {
            for site in sites {
                // do_industry_h uses the larger ore limit for north-side coal, too.
                let limit = resource == .coal && site.x < point.x ? 1_000 : 10_000
                guard plant.inventory[resource] < limit,
                    let stock = world.buildings[site]?.inventory[resource], stock > 0,
                    withdraw(.jobs, amount: resource == .ore ? 9 : 18, at: point)
                else { continue }
                let loaded = (stock + 1) / 2
                plant.inventory[resource] += loaded
                world.buildings[site]?.inventory[resource] -= loaded
            }
        }
        let raw = min(625, plant.inventory.ore)
        if raw > 0 && plant.inventory.steel < 20_480 {
            var steel = 0
            for divisor in [1, 2, 5] {
                if withdraw(.jobs, amount: raw / (2 * divisor) / 70 + 1, at: point) {
                    steel = raw / divisor / 17
                    world[point].pollution += 5 / divisor
                    break
                }
            }
            // Even a power shortage consumes the full ore input.
            plant.inventory.ore -= steel * 17
            accounts.oreUsed += steel * 17
            plant.isPowered = requestPower(steel * 200, at: point, excludingWindmills: true)
            let fuel: SteelBatchFuel
            if plant.isPowered {
                fuel = .grid
            } else if plant.inventory.coal >= steel * 2 {
                plant.inventory.coal -= steel * 2
                accounts.coalUsed += steel * 2
                plant.isPowered = steel > 0
                fuel = .coal
            } else {
                steel /= 5
                fuel = .unfueled
            }
            plant.activity += steel
            plant.inventory.steel += steel
            if steel > 0 {
                let batch = SteelBatch(fuel: fuel, steel: steel)
                plant.lastSteelBatch = batch
                plant.steelBatches?.record(batch)
            }
        }
        loadOutput(.steel, from: &plant)
    }
}
