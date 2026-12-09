public enum TradeSetting: Sendable {
    case exchange, importing, exporting
}

public struct TradeValues: Codable, Equatable, Sendable {
    public internal(set) var imports: [Commodity: Int] = [:]
    public internal(set) var exports: [Commodity: Int] = [:]
}

public struct PortTrade: Codable, Equatable, Sendable {
    public internal(set) var current = TradeValues()
    public internal(set) var previous = TradeValues()
    public internal(set) var exportRemainder = 0
}

extension Commodity {
    fileprivate var portRate: Int {
        switch self {
        case .food, .ore: 1
        case .coal: 50
        case .goods: 3
        case .steel: 100
        case .jobs, .waste: 0
        }
    }
}

extension Simulation {
    /// Returns false for unsupported settings, including waste and port labor.
    @discardableResult
    public mutating func setTrade(
        _ setting: TradeSetting, for resource: Commodity, enabled: Bool, at point: Position
    ) -> Bool {
        guard var building = world.building(at: point) else { return false }
        let key: WritableKeyPath<Building, Set<Commodity>>
        switch (building.kind, setting) {
        case (.market, .exchange) where Commodity.marketOptions.contains(resource): key = \.exchange
        case (.port, .importing) where Commodity.portOptions.contains(resource): key = \.imports
        case (.port, .exporting) where Commodity.portOptions.contains(resource): key = \.exports
        default: return false
        }
        if enabled {
            building[keyPath: key].insert(resource)
        } else {
            building[keyPath: key].remove(resource)
        }
        world.buildings[building.origin] = building
        return true
    }

    mutating func updatePort(at origin: Position) {
        guard let port = world.buildings[origin], var trade = port.trade else { return }
        var imports = 0
        var exports = 0
        for point in loadingSites(for: port) {
            guard let link = world.buildings[point], let capacity = link.kind.capacity else { continue }
            var stock = link.inventory
            for resource in Commodity.portOptions {
                if port.imports.contains(resource) {
                    let quantity = max(0, capacity[resource] - stock[resource]) / 2
                    stock[resource] += quantity
                    let value = quantity * resource.portRate
                    trade.current.imports[resource, default: 0] += value
                    imports += value
                }
                if port.exports.contains(resource) {
                    let quantity = stock[resource] / 2
                    stock[resource] -= quantity
                    let value = quantity * resource.portRate
                    trade.current.exports[resource, default: 0] += value
                    exports += value
                }
            }
            world.buildings[point]?.inventory = stock
        }
        if day.isMultiple(of: Self.daysPerMonth) {
            trade.previous = trade.current
            trade.current = TradeValues()
        }
        if imports > 0 || exports > 0 {
            accounts.hasTraded = true
            sustainability.tradeInterrupted = true
            technology.recordTrade(imports: imports, exports: exports)
        }
        accounts.importCost += imports
        let proceeds = exports + trade.exportRemainder
        accounts.exportTax += proceeds / 100
        trade.exportRemainder = proceeds % 100
        world.buildings[origin]?.trade = trade
    }
}
