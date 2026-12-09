extension Building {
    public static let recyclingWastePerBatch = 500

    /// Ore recovered from a batch of waste when the centre has power and workers.
    public var recycledOrePerBatch: Int {
        guard kind == .recycling else { return 0 }
        return min(400, 5 * (10 + 50 * constructionTechnology / 1_000_000))
    }
}

extension Simulation {
    private mutating func recordExtractionOrDumping() {
        accounts.hasExtractedOrDumped = true
        sustainability.extractionInterrupted = true
    }

    mutating func updateMine(at point: Position) {
        guard var mine = world.buildings[point] else { return }
        if mine.kind == .coalMine {
            if mine.remainingReserve == -1 { return }
            if mine.inventory.coal < 99_000 {
                let area = point.neighborhood(radius: 8)
                mine.remainingReserve = area.reduce(0) { $0 + world[$1].coal }
                if let seam = area.first(where: { world[$0].coal > 0 }) {
                    if withdraw(.jobs, amount: 900 - mine.inventory.jobs, at: point) {
                        mine.inventory.jobs = 0
                        world[seam].coal -= 1
                        mine.inventory.coal += 1_000
                        accounts.taxableCoal += 1_000
                        accounts.coalMade += 1_000
                        recordExtractionOrDumping()
                        world[point].pollution += 3
                    } else if withdraw(.jobs, amount: 90, at: point) {
                        mine.inventory.jobs += 90
                    } else if withdraw(.jobs, amount: 18, at: point) {
                        mine.inventory.jobs += 18
                    }
                } else {
                    mine.inventory.coal = 0
                    mine.remainingReserve = -1
                }
            }
            loadOutput(.coal, from: &mine, jobs: 18)
        } else {
            if mine.inventory.ore < 95_000 {
                let area = mine.footprint
                mine.remainingReserve = area.reduce(0) { $0 + world[$1].ore }
                if let seam = area.first(where: { world[$0].ore > 0 }),
                    withdraw(.jobs, amount: 200, at: point)
                {
                    world[seam].ore -= 1
                    mine.inventory.ore += 5_000
                    accounts.oreMade += 5_000
                    recordExtractionOrDumping()
                }
            }
            loadOutput(.ore, from: &mine, jobs: 9)
            if day.isMultiple(of: 128) && mine.remainingReserve == 0 {
                world.remove(mine)
                for cell in mine.footprint { world[cell].terrain = .water }
                world.connectRivers()
                power.remap(in: world)
                return
            }
        }
        world.buildings[point] = mine
    }

    mutating func updateWaste(at point: Position) {
        guard var facility = world.buildings[point] else { return }
        if facility.kind == .landfill {
            if let fullSince = facility.fullSince {
                if day - fullSince >= 200 * Self.daysPerYear { world.remove(facility) }
                return
            }
            for site in loadingSites(for: facility) {
                let groups = (world.buildings[site]?.inventory.waste ?? 0) / 10
                world.buildings[site]?.inventory.waste -= groups * 10
                facility.inventory.waste += groups
                facility.activity += groups
                // A connected tip interrupts the streak even on an empty delivery.
                recordExtractionOrDumping()
            }
            if day.isMultiple(of: 100) && facility.inventory.waste >= 10_000_000 {
                facility.fullSince = day
            }
        } else {
            recycle(in: &facility)
        }
        facility.finishPeriod(on: day)
        world.buildings[point] = facility
    }

    private mutating func recycle(in plant: inout Building) {
        let point = plant.origin
        accounts.operating.recycling += 3
        for site in loadingSites(for: plant) {
            let quantity = min(world.buildings[site]?.inventory.waste ?? 0, max(0, 20_000 - plant.inventory.waste))
            plant.inventory.waste += quantity
            world.buildings[site]?.inventory.waste -= quantity
        }
        if !plant.isPowered { plant.isPowered = requestPower(500, at: point, excludingWindmills: true) }
        if plant.inventory.ore < 131_072, plant.inventory.waste > Building.recyclingWastePerBatch, plant.isPowered,
            withdraw(.jobs, amount: 10, at: point)
        {
            plant.isPowered = requestPower(250, at: point, excludingWindmills: true)
            plant.inventory.waste -= Building.recyclingWastePerBatch
            let ore = plant.recycledOrePerBatch
            plant.inventory.ore += ore
            accounts.oreMade += ore
            plant.activity += 1
        }
        loadOutput(.ore, from: &plant, jobs: 9)
        if plant.inventory.ore > 131_072 * 9 / 10 && plant.inventory.waste > 18_000 {
            plant.inventory.waste -= 100
        }
    }
}
