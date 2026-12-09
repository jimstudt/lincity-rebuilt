extension Simulation {
    mutating func updateTransport(at origin: Position) {
        guard var link = world.buildings[origin], link.kind.isTransport,
            let capacity = link.kind.capacity
        else { return }
        link.releaseTransportBacklog(upTo: capacity)
        var local = link.inventory
        if link.kind == .road || link.kind == .rail {
            let rail = link.kind == .rail
            accounts.transportCost += rail ? 3 : 1
            if day.isMultiple(of: rail ? 30 : 20) { world[origin].pollution += 1 }
            if day.isMultiple(of: rail ? 16 : 32), local.goods > 0, local.waste < capacity.waste {
                local.goods -= 1
                local.waste += 1
            }
            if rail, day.isMultiple(of: 128), local.steel > 0, local.waste < capacity.waste {
                local.steel -= 1
                local.waste += 1
            }
        }

        let neighbors = world.transportNeighbors(at: origin).compactMap { point in
            world.buildings[point].flatMap { neighbor in
                neighbor.kind.capacity.map { (point: point, stock: neighbor.inventory, capacity: $0) }
            }
        }
        if !neighbors.isEmpty {
            var stocks = [local] + neighbors.map(\.stock)
            let capacities = [capacity] + neighbors.map(\.capacity)
            Self.balanceTransportStocks(&stocks, capacities: capacities)
            local = stocks[0]
            for (neighbor, stock) in zip(neighbors, stocks.dropFirst()) {
                world.buildings[stockAt: neighbor.point] = stock
            }
            if local.waste >= capacity.waste {
                local.waste -= 20
                world[origin].pollution += 1
            }
        }
        link.inventory = local
        world.buildings[origin] = link
    }

    /// Equalize raw stock across the cells that can still hold more. Prefer the active cell for rounding.
    private static func balanceTransportStocks(_ stocks: inout [Inventory], capacities: [Inventory]) {
        for resource in Commodity.allCases {
            let total = stocks.reduce(0) { $0 + $1[resource] }
            guard total > 0 else { continue }
            var remaining = total
            var slots = stocks.count
            if capacities.contains(where: { $0[resource] < total / stocks.count }) {
                // Remove smaller, saturated tiles from the averaging pool first.
                for limit in capacities.map({ $0[resource] }).sorted() {
                    guard limit < remaining / slots else { break }
                    remaining -= limit
                    slots -= 1
                }
            }
            let share = remaining / slots
            var remainder = total
            for index in stocks.indices {
                stocks[index][resource] = min(share, capacities[index][resource])
                remainder -= stocks[index][resource]
            }
            for index in stocks.indices where remainder > 0 {
                let extra = min(remainder, capacities[index][resource] - stocks[index][resource])
                stocks[index][resource] += extra
                remainder -= extra
            }
        }
    }

    mutating func updateMarket(at origin: Position) {
        let count = world.markets.count
        guard count > 0, let limits = BuildingKind.market.capacity else { return }
        for index in 0...(count / 4) {
            world.markets.swapAt(index, random.index(upperBound: count))
        }
        // Exchange order affects the stock offered to the next connection.
        let edges = [
            origin.offset(-1, 0), origin.offset(-1, 1), origin.offset(0, -1), origin.offset(1, -1),
            origin.offset(2, 0), origin.offset(2, 1), origin.offset(0, 2), origin.offset(1, 2),
        ]
        var connections = 0
        for point in edges where world.buildings[point]?.kind.isTransport == true {
            exchange(at: origin, with: point)
            connections += 1
        }
        for resource in [Commodity.food, .jobs, .goods] {
            if let stock = world.buildings[origin]?.inventory[resource], stock > limits[resource] {
                world.buildings[origin]?.inventory[resource] = limits[resource]
            }
        }
        withdraw(.jobs, amount: 1 + 3 * connections / 5, at: origin)
        if let stock = world.buildings[origin]?.inventory {
            for resource in Commodity.allCases { daily.markets[resource] += stock[resource] }
        }
    }

    mutating func exchange(at origin: Position, with point: Position) {
        guard let market = world.buildings[origin], market.kind == .market,
            let link = world.buildings[point], link.kind.isTransport,
            let limits = market.kind.capacity, let capacity = link.kind.capacity
        else { return }
        var local = market.inventory
        var remote = link.inventory
        for resource in Commodity.allCases where resource == .waste || market.exchange.contains(resource) {
            // Both integer divisions truncate independently in deal_with_transport.
            let ratio = 1_000 * limits[resource] / (limits[resource] + capacity[resource])
            let combined = local[resource] + remote[resource]
            let marketTarget = combined * ratio / 1_000
            let minimumMarket = max(0, combined - capacity[resource])
            // Older cities can already have excess market stock. Let it drain as room opens.
            let maximumMarket = max(limits[resource], local[resource])
            local[resource] = min(maximumMarket, max(minimumMarket, marketTarget))
            remote[resource] = combined - local[resource]
        }
        if link.kind == .track, local.waste >= 99 * limits.waste / 100 {
            local.waste -= 7 * limits.waste / 10
            world[origin].pollution += 3_000
        }
        world.buildings[stockAt: origin] = local
        world.buildings[stockAt: point] = remote
    }
}

extension Building {
    /// Park excess from an older save outside the live transport inventory.
    mutating func stageExcessTransportStock(upTo capacity: Inventory) {
        var backlog = Inventory()
        for resource in Commodity.allCases where inventory[resource] > capacity[resource] {
            backlog[resource] = inventory[resource] - capacity[resource]
            inventory[resource] = capacity[resource]
        }
        if backlog != Inventory() { transportBacklog = backlog }
    }

    fileprivate mutating func releaseTransportBacklog(upTo capacity: Inventory) {
        guard var backlog = transportBacklog else { return }
        for resource in Commodity.allCases {
            let loaded = min(backlog[resource], capacity[resource] - inventory[resource])
            inventory[resource] += loaded
            backlog[resource] -= loaded
        }
        transportBacklog = backlog == Inventory() ? nil : backlog
    }
}
