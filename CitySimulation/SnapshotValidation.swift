extension Simulation {
    /// Validate authoritative state before deriving any indices or using decoded coordinates.
    func validateSnapshot(allowsLegacyTransportOverflow: Bool = false) throws {
        guard day >= 0, day < Int.max, history.count == day / 100 + (day % 100 == 99 ? 1 : 0),
            (lastYear != nil) == (day >= Self.daysPerYear - 1)
        else {
            throw SnapshotError.invalidState("The calendar and saved reports disagree.")
        }
        let samples = day % Self.daysPerMonth + (day < Self.daysPerMonth ? 0 : 1)
        guard month.isValid(samples: samples),
            history.enumerated().allSatisfy({ $0.element.isValid(samples: $0.offset == 0 ? 99 : 100) }),
            day % 100 != 99 || history.last == month
        else {
            throw SnapshotError.invalidState("Monthly totals disagree with the saved day.")
        }
        guard visitOrder.isValid else {
            throw SnapshotError.invalidState("The map traversal order is incomplete.")
        }
        guard
            [cursors.deposits, cursors.withdrawals].allSatisfy({ table in
                table.allSatisfy { side, index in (1...4).contains(side) && (0..<(4 * side)).contains(index) }
            })
        else { throw SnapshotError.invalidState("A transport search starts outside its building perimeter.") }

        guard technology.level >= 0, technology.peak >= technology.level, technology.peak <= Int32.max,
            (0...100).contains(universityIntake),
            BuildingKind.allCases.allSatisfy({ kind in
                let enabled = availableTools.contains(kind)
                return kind.isAvailable(at: technology.level, previouslyAvailable: enabled) == enabled
            })
        else { throw SnapshotError.invalidState("Technology or construction availability is inconsistent.") }

        guard world.hasValidOwnership, world.startingFocus.isOnMap else {
            throw SnapshotError.invalidState(
                "Check the 100×100 map, building footprints and facility registries.")
        }
        for position in World.positions {
            let cell = world[position]
            guard cell.isValid, cell.owner == nil || cell.terrain == .grass,
                world.fires[position]?.isValid(for: cell.terrain) != false
            else {
                throw SnapshotError.invalidState("Invalid terrain, reserves or fire state at \(position).")
            }
        }
        for building in world.buildings.values {
            guard building.isValid(on: day, allowsLegacyTransportOverflow: allowsLegacyTransportOverflow),
                building.coverageAnimationStarted.map({ $0 <= artworkTime }) != false,
                building.kind != .landfill || building.footprint.allSatisfy({ world[$0].wasLandfill })
            else {
                throw SnapshotError.invalidState(
                    "Invalid \(building.kind.rawValue) state at \(building.origin).")
            }
        }
        try power.validate(in: world)
        try validateStatistics()
        try validateOutcomes()
    }

    private func validateStatistics() throws {
        let counts = [
            populationPool, population.housedAverage, population.peak, population.births,
            population.naturalDeaths, population.pollutionDeaths, population.starvationDeaths,
            population.unemployedDays, daily.housed, daily.starving, daily.unemployed, daily.unnaturalDeaths,
        ]
        let trends = [
            population.pollutionHistory, population.starvationHistory, population.unemploymentHistory,
        ]
        guard counts.allSatisfy({ $0 >= 0 && $0 < Int.max / 2 }), populationPool <= Int32.max,
            population.peak >= population.housedAverage, daily.markets.isValid,
            trends.allSatisfy({ $0.isFinite && $0 >= 0 })
        else {
            throw SnapshotError.invalidState("The population or welfare history is invalid.")
        }
        let percentages = [
            rates.income, rates.coal, rates.goods, rates.imports, rates.transport, rates.unemployment,
        ]
        let totals = [
            accounts.taxableJobs, accounts.taxableGoods, accounts.taxableCoal, accounts.unemployment,
            accounts.transportCost, accounts.importCost, accounts.exportTax, accounts.goodsMade,
            accounts.goodsUsed,
            accounts.coalMade, accounts.coalUsed, accounts.oreMade, accounts.oreUsed,
        ]
        guard percentages.allSatisfy({ (0...100).contains($0) }),
            totals.allSatisfy({ (0...Int.max / 10_000_000).contains($0) }),
            accounts.operating.isValid, (-Int.max / 2...Int.max / 2).contains(treasury),
            lastYear?.isValid != false
        else {
            throw SnapshotError.invalidState("The treasury, rates or annual accounts are invalid.")
        }
    }

    private func validateOutcomes() throws {
        let years = [
            sustainability.extractionFreeYears, sustainability.tradeFreeYears,
            sustainability.stableMoneyYears, sustainability.stablePopulationYears,
            sustainability.stableTechnologyYears, sustainability.fireCoverageYears,
        ]
        guard years.allSatisfy({ $0 >= 0 && $0 <= day / Self.daysPerYear }),
            sustainability.populationBaseline >= 0, sustainability.technologyHigh >= 0,
            flights.attempts >= 0, flights.attempts <= Int32.max,
            (0...flights.attempts).contains(flights.consecutiveSuccesses),
            (0...flights.attempts * 1_000).contains(flights.evacuated)
        else {
            throw SnapshotError.invalidState("Sustainability or launch counters are inconsistent.")
        }
        var previousDay = 0
        for event in events {
            let eventDay: Int
            switch event {
            case .fireStarted(let date, let point), .launchReady(let date, let point),
                .launchResult(let date, let point, _):
                guard point.isOnMap else {
                    throw SnapshotError.invalidState("An incident lies outside the map.")
                }
                eventDay = date
            case .sustainabilityAchieved(let date): eventDay = date
            case .evacuationComplete(let date, let total):
                guard (0...flights.evacuated).contains(total) else {
                    throw SnapshotError.invalidState("An evacuation total is inconsistent.")
                }
                eventDay = date
            }
            if case .launchResult(_, _, .evacuation(let count)) = event, !(0...1_000).contains(count) {
                throw SnapshotError.invalidState("A flight exceeds its passenger capacity.")
            }
            guard eventDay >= previousDay && eventDay <= day else {
                throw SnapshotError.invalidState("City notifications are out of chronological order.")
            }
            previousDay = eventDay
        }
    }
}

extension PowerNetwork {
    fileprivate func validate(in world: World) throws {
        let topology = PowerNetwork(world: world)
        guard membership == topology.membership, grids.count == topology.grids.count,
            delivered.allSatisfy({
                world.providers.contains($0.key) && $0.value >= 0 && $0.value <= Int32.max
            })
        else {
            throw SnapshotError.invalidState("The power grid or delivery registry does not match the map.")
        }
        for (index, grid) in grids.enumerated() {
            let expected = topology.grids[index]
            guard grid.lines == expected.lines, grid.pendingGeneration == expected.pendingGeneration,
                grid.remaining >= 0, grid.overlayDemand >= 0, grid.demand >= grid.overlayDemand,
                grid.demand <= Int32.max
            else {
                throw SnapshotError.invalidState(
                    "Power grid \(index) has inconsistent generation, losses or demand.")
            }
        }
    }
}

extension MonthlyStatistics {
    fileprivate func isValid(samples: Int) -> Bool {
        sampleCount == samples && marketTotals.isValid
            && (closingMarkets?.isValid ?? true)
            && (closingPopulation ?? 0) >= 0
            && [populationSum, starvingSum, unemployedSum, unnaturalDeaths, closingTechnology, closingPool]
                .allSatisfy { $0 >= 0 && $0 < Int.max / 1_000 }
    }
}

extension OperatingCosts {
    fileprivate var isValid: Bool {
        [universities, recycling, deaths, health, rocketPads, schools, windmills, fire, cricket]
            .allSatisfy { $0 >= 0 && $0 < Int.max / 10_000_000 }
    }
}

extension AnnualReport {
    fileprivate var isValid: Bool {
        operating.isValid
            && [income, coal, goods, exports, interest, unemployment, transport, imports]
                .allSatisfy { $0 >= 0 && $0 < Int.max / 16 }
    }
}
