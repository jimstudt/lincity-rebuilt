extension Cell {
    var isValid: Bool {
        (0...1_000).contains(ore) && (0...199_980).contains(coal)
            && pollution >= 0 && pollution <= Int32.max
            && coverage.isSubset(of: [.health, .fire, .cricket])
    }
}

extension FireProgress {
    func isValid(for terrain: Cell.Terrain) -> Bool {
        switch terrain {
        case .fire(let elapsed):
            return (0...6_001).contains(elapsed) && recoveryDays == nil
                && scaledGrace >= .zero && scaledGrace <= .seconds(15) * Simulation.daysPerYear
        case .burnt:
            guard let recoveryDays else { return false }
            return (0...12_000).contains(recoveryDays) && scaledGrace == .zero
        default: return false
        }
    }
}

extension Inventory {
    var isValid: Bool {
        Commodity.allCases.allSatisfy { self[$0] >= 0 && self[$0] < Int.max / 10_000 }
    }
}

extension Building {
    func isValid(on day: Int, allowsLegacyTransportOverflow: Bool) -> Bool {
        guard kind != .water, constructionTechnology >= 0, constructionTechnology <= Int32.max,
            (0...ratedOutput).contains(generation), (0...100).contains(rocket?.progress ?? 0),
            (kind == .rocketPad) == (rocket != nil), (kind == .port) == (trade != nil),
            rocket?.hasFlown != true || rocket?.progress == 100,
            exchange.isSubset(of: kind == .market ? Commodity.marketOptions : []),
            imports.isSubset(of: kind == .port ? Commodity.portOptions : []),
            exports.isSubset(of: kind == .port ? Commodity.portOptions : []),
            trade?.isValid != false
        else { return false }

        if kind.residenceLimit != nil {
            // Births and migration can outpace crowding departures on consecutive days.
            guard population >= 0, population <= Int32.max, (-300...10).contains(employment),
                (0...2_000).contains(birthModifier), deathModifier >= 0, deathModifier <= Int32.max,
                lastStarvationDay.map({ (0...day).contains($0) }) != false
            else { return false }
        } else if population != 0 || lastStarvationDay != nil {
            return false
        }

        if let fullSince {
            guard kind == .landfill, (0...day).contains(fullSince), inventory.waste >= 10_000_000,
                day - fullSince < 200 * Simulation.daysPerYear
            else { return false }
        }
        if let remainingReserve {
            guard kind == .oreMine || kind == .coalMine, remainingReserve >= (kind == .coalMine ? -1 : 0)
            else { return false }
        }
        if let windmillCycle {
            guard kind == .windmill, (1...3).contains(windmillCycle.stage),
                (.zero ... .milliseconds(160) * Simulation.daysPerYear).contains(windmillCycle.remaining)
            else { return false }
        }
        if let coverageAnimationStarted {
            guard kind == .cricketPitch || kind == .fireStation, coverageAnimationStarted >= .zero
            else { return false }
        }
        if let lastGoodsBatch {
            guard kind == .lightIndustry, (1...1_800).contains(lastGoodsBatch) else { return false }
        }
        if goodsBatches != nil || previousGoodsBatches != nil {
            guard kind == .lightIndustry, goodsBatches?.isValid == true, previousGoodsBatches?.isValid != false
            else { return false }
        }
        if let lastSteelBatch {
            guard kind == .heavyIndustry, lastSteelBatch.isValid else { return false }
        }
        if steelBatches != nil || previousSteelBatches != nil {
            guard kind == .heavyIndustry, steelBatches?.isValid == true, previousSteelBatches?.isValid != false
            else { return false }
        }
        guard kind == .pottery || potterySupplyShortage == nil else { return false }
        guard kind == .commune
            || (communeShippedSteelOnDay40 == nil && communeSteelOnly == nil && usesAlternateCommuneAnimation == nil)
        else { return false }
        // Light industry can spend 35 stored jobs on a 30-job batch plus two loads per input.
        let minimumJobs = kind == .lightIndustry ? -5 : 0
        guard inventory.jobs >= minimumJobs, inventory.jobs <= Int32.max,
            Commodity.allCases.filter({ $0 != .jobs }).allSatisfy({
                inventory[$0] >= 0 && inventory[$0] <= Int32.max
            })
        else { return false }
        if let transportBacklog {
            guard kind.isTransport, transportBacklog != Inventory(),
                Commodity.allCases.allSatisfy({ (0...Int(Int32.max)).contains(transportBacklog[$0]) })
            else { return false }
        }
        if kind.isTransport, let capacity = kind.capacity, !allowsLegacyTransportOverflow || transportBacklog != nil {
            guard Commodity.allCases.allSatisfy({ inventory[$0] <= capacity[$0] }) else { return false }
        }
        let counters = [
            activity, previousActivity, technologyProduced, inactiveMonths, researchDelay, goodsSold,
        ]
        return counters.allSatisfy { $0 >= 0 && $0 < Int.max / 2 } && (0...20).contains(closedDays)
            && (0...10).contains(workshopCycle.stage) && workshopCycle.remaining >= .zero
            && workshopCycle.remaining <= .milliseconds(300) * Simulation.daysPerYear
    }

}

extension PortTrade {
    fileprivate var isValid: Bool {
        guard (0..<100).contains(exportRemainder) else { return false }
        return [current.imports, current.exports, previous.imports, previous.exports].allSatisfy { values in
            values.allSatisfy {
                Commodity.portOptions.contains($0.key) && $0.value >= 0 && $0.value < Int.max / 2
            }
        }
    }
}
