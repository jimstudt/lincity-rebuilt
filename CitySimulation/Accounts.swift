public struct TaxRates: Codable, Equatable, Sendable {
    public internal(set) var income = 8
    public internal(set) var coal = 20
    public internal(set) var goods = 1
    public internal(set) var unemployment = 15
    public internal(set) var transport = 14
    public internal(set) var imports = 1
}

public struct OperatingCosts: Codable, Equatable, Sendable {
    public internal(set) var universities = 0
    public internal(set) var recycling = 0
    public internal(set) var deaths = 0
    public internal(set) var health = 0
    public internal(set) var rocketPads = 0
    public internal(set) var schools = 0
    public internal(set) var windmills = 0
    public internal(set) var fire = 0
    public internal(set) var cricket = 0

    public var total: Int {
        universities + recycling + deaths + health + rocketPads + schools + windmills + fire + cricket
    }
}

public struct AnnualReport: Codable, Equatable, Sendable {
    public let hasTraded: Bool
    public let hasExtractedOrDumped: Bool
    public let income: Int
    public let coal: Int
    public let goods: Int
    public let exports: Int
    public let operating: OperatingCosts
    public let interest: Int
    public let unemployment: Int
    public let transport: Int
    public let imports: Int

    public var revenue: Int { income + coal + goods + exports }
    public var expenses: Int { operating.total + interest + unemployment + transport + imports }

    init(accounts: ResourceAccounts, rates: TaxRates, treasury: Int, technology: Int) {
        hasTraded = accounts.hasTraded
        hasExtractedOrDumped = accounts.hasExtractedOrDumped
        income = accounts.taxableJobs * rates.income / 100
        coal = accounts.taxableCoal * rates.coal / 100
        let base = accounts.taxableGoods * rates.goods / 100
        goods = base + Int(Float(base * rates.goods) * Float(technology) / 2_000_000)
        let thresholds = [25_000, 50_000, 100_000, 200_000, 400_000, 800_000]
        let discount = thresholds.reduce(0) { $0 + max(0, accounts.exportTax - $1) / 10 }
        exports = accounts.exportTax - discount

        // Interest is assessed after all revenue and before any expense.
        let balance = treasury + income + coal + goods + exports
        interest = min(1_000_000, max(0, -balance / 1_000) * 15)
        var costs = accounts.operating
        let band = technology / 10_000
        costs.health = costs.health * band * 9 / 100
        costs.fire = costs.fire * band * 6 / 100
        operating = costs
        unemployment = accounts.unemployment * rates.unemployment / 100
        transport = accounts.transportCost * rates.transport / 100
        imports = accounts.importCost * rates.imports / 100
    }
}

extension Simulation {
    #if DEBUG
    public mutating func addTestingCredits() {
        treasury += 1_000_000
    }
    #endif

    mutating func closeYear() {
        let report = AnnualReport(
            accounts: accounts, rates: rates, treasury: treasury, technology: technology.level)
        lastYear = report
        treasury = min(2_000_000_000, max(-2_000_000_000, treasury + report.revenue - report.expenses))
    }
}
