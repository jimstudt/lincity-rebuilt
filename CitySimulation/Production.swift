/// Workshop and windmill cycles tick from active simulation time.
/// Workshops use the completed cycle to release pollution.
struct AnimationCycle: Codable, Equatable, Sendable {
    var stage = 0
    private(set) var remaining: Duration = .zero

    mutating func elapse(yearDuration: Duration) {
        // Scale both sides by days per year to avoid rounding partial milliseconds.
        remaining = max(.zero, remaining - yearDuration)
    }

    mutating func advance(stages: Int, interval: Duration) -> Bool {
        guard remaining == .zero else { return false }
        remaining = interval * Simulation.daysPerYear
        stage += 1
        guard stage > stages else { return false }
        stage = 1
        return true
    }
}

extension Simulation {
    mutating func updateFarm(at point: Position) {
        guard var farm = world.buildings[point] else { return }
        farm.isPowered = false
        let baseline = 30
        if withdraw(.jobs, amount: 1, at: point) {
            let crew: Int
            if withdraw(.jobs, amount: 13, at: point) {
                crew = 13
            } else if withdraw(.jobs, amount: 3, at: point) {
                crew = 3
            } else {
                crew = 0
            }
            farm.isPowered = requestPower(50, at: point)
            // The smaller powered crews scale only the construction bonus.
            let output: Int
            switch crew {
            case 13: output = farm.isPowered ? farm.fullCrewPoweredFarmOutput : 137
            case 3: output = farm.isPowered ? 550 + farm.farmBonus / 4 : baseline + 34
            default: output = farm.isPowered ? 550 + farm.farmBonus / 8 : baseline + 17
            }
            if deposit(.food, amount: output, at: point) {
                farm.activity += 1
            } else if crew > 0 {
                deposit(.jobs, amount: crew, at: point)
            }
            if farm.isPowered && day.isMultiple(of: 128) { withdraw(.waste, amount: 768, at: point) }
        } else {
            deposit(.food, amount: baseline, at: point)
        }
        farm.finishPeriod(on: day, length: Self.daysPerYear)
        world.buildings[point] = farm
    }

    mutating func updateCommune(at point: Position) {
        guard var commune = world.buildings[point] else { return }
        let before = commune.activity
        if deposit(.coal, amount: 2, at: point) { commune.activity += 1 }
        if deposit(.ore, amount: 6, at: point) { commune.activity += 1 }
        if withdraw(.waste, amount: 20, at: point) { commune.activity += 1 }
        let movedSupplies = commune.activity > before
        if day.isMultiple(of: 10) {
            let shippedSteel = deposit(.steel, amount: 2, at: point)
            if shippedSteel { commune.activity += 1 }
            if day % Self.daysPerMonth == 40 {
                commune.communeShippedSteelOnDay40 = shippedSteel
                commune.communeSteelOnly = nil
            }
        }
        if day % Self.daysPerMonth == 48 {
            let shippedSteelOnDay40 = commune.communeShippedSteelOnDay40 ?? commune.communeSteelOnly
            commune.usesAlternateCommuneAnimation = shippedSteelOnDay40 == true && movedSupplies
            commune.inactiveMonths = max(0, commune.inactiveMonths + (commune.activity == 0 ? 1 : -1))
            commune.previousActivity = commune.activity
            commune.activity = 0
            if commune.inactiveMonths > 120 {
                world.remove(commune)
                for cell in commune.footprint { world.install(Building(.park, at: cell)) }
                return
            }
        }
        world.buildings[point] = commune
    }

    mutating func updateWorkshop(at point: Position) {
        guard var shop = world.buildings[point] else { return }
        shop.workshopCycle.elapse(yearDuration: clock.yearDuration(for: clock.speed))
        var stock = shop.inventory
        switch shop.kind {
        case .pottery:
            if shop.closedDays > 0 {
                shop.closedDays -= 1
                // Keep the shortage pose through the last closed day, until the retry.
                shop.potterySupplyShortage = true
                shop.finishPeriod(on: day)
                world.buildings[point] = shop
                return
            }
            if stock.goods < Building.potteryGoodsLimit {
                if stock.ore < 440 && withdraw(.ore, amount: 220, at: point) { stock.ore += 220 }
                if stock.coal < 78 && withdraw(.coal, amount: 42, at: point) { stock.coal += 42 }
                if stock.jobs < 630 && withdraw(.jobs, amount: 70, at: point) { stock.jobs += 70 }
                guard stock.ore > 11, stock.coal > 2, stock.jobs > 35 else {
                    shop.inventory = stock
                    shop.closedDays = 20
                    shop.potterySupplyShortage = true
                    shop.workshopCycle.stage = 1
                    shop.finishPeriod(on: day)
                    world.buildings[point] = shop
                    return
                }
                stock.ore -= 11
                stock.coal -= 2
                stock.jobs -= 35
                stock.goods += 35
                shop.activity += 1
            }
            shop.potterySupplyShortage = nil
            if shop.workshopCycle.advance(stages: 10, interval: .milliseconds(280)) {
                world[point].pollution += 1
            }
        case .mill:
            if stock.food < 500 && withdraw(.food, amount: 51, at: point) { stock.food += 51 }
            if stock.coal < 50 {
                if withdraw(.coal, amount: 4, at: point) || requestPower(240, at: point) { stock.coal += 4 }
            }
            var running = stock.goods >= 200
            if !running, stock.food > 37, stock.coal > 1 {
                if withdraw(.jobs, amount: 35, at: point) {
                    stock.food -= 37
                    stock.coal -= 1
                    stock.goods += 75
                    shop.activity += 1
                    running = true
                } else {
                    shop.workshopCycle.stage = 0
                }
            }
            if running && shop.workshopCycle.advance(stages: 6, interval: .milliseconds(300)) {
                world[point].pollution += 1
            }
        case .blacksmith:
            if stock.coal < 100 && withdraw(.coal, amount: 6, at: point) { stock.coal += 6 }
            if stock.goods < 200, stock.coal >= 1, withdraw(.steel, amount: 1, at: point) {
                stock.goods += 50
                stock.coal -= 1
            }
            if withdraw(.jobs, amount: 35, at: point) {
                if stock.goods > 50 && deposit(.goods, amount: 49, at: point) {
                    stock.goods -= 49
                    shop.goodsSold += 49
                    shop.activity += 1
                } else {
                    deposit(.jobs, amount: 35, at: point)
                }
            } else {
                shop.workshopCycle.stage = 0
            }
            if shop.goodsSold > 5_000 && shop.workshopCycle.advance(stages: 6, interval: .milliseconds(200)) {
                shop.goodsSold = 0
                world[point].pollution += 1
            }
        default: return
        }
        if shop.kind != .blacksmith, stock.goods > 0, deposit(.goods, amount: stock.goods, at: point) {
            stock.goods = 0
        }
        shop.inventory = stock
        shop.finishPeriod(on: day)
        world.buildings[point] = shop
    }
}
