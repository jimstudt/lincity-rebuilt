/// Player construction tools, in the order of the original group table (B1).
public enum BuildingKind: String, CaseIterable, Codable, Sendable {
    case powerLine
    case solarPlant
    case substation
    case residenceLL
    case farm
    case market
    case track
    case coalMine
    case rail
    case coalPlant
    case road
    case lightIndustry
    case university
    case commune
    case oreMine
    case landfill
    case port
    case heavyIndustry
    case park
    case recycling
    case water
    case healthCentre
    case rocketPad
    case windmill
    case monument
    case school
    case blacksmith
    case mill
    case pottery
    case fireStation
    case cricketPitch
    case residenceML
    case residenceHL
    case residenceLH
    case residenceMH
    case residenceHH

    public struct Rules: Sendable {
        public let side: Int
        public let unlock: Int
        public let base: Int
        public let multiplier: Int
        public let demolition: Int
        public let firePercent: Int
    }

    public var rules: Rules {
        switch self {
        case .powerLine:
            Rules(side: 1, unlock: 200, base: 100, multiplier: 2, demolition: 100, firePercent: 0)
        case .solarPlant:
            Rules(side: 4, unlock: 500, base: 500_000, multiplier: 5, demolition: 100_000, firePercent: 33)
        case .substation:
            Rules(side: 2, unlock: 200, base: 500, multiplier: 2, demolition: 100, firePercent: 50)
        case .residenceLL:
            Rules(side: 3, unlock: 0, base: 1_000, multiplier: 25, demolition: 1_000, firePercent: 75)
        case .farm:
            Rules(side: 4, unlock: 0, base: 1_000, multiplier: 20, demolition: 100, firePercent: 20)
        case .market:
            Rules(side: 2, unlock: 0, base: 100, multiplier: 25, demolition: 100, firePercent: 80)
        case .track:
            Rules(side: 1, unlock: 0, base: 1, multiplier: 25, demolition: 10, firePercent: 4)
        case .coalMine:
            Rules(side: 4, unlock: 85, base: 10_000, multiplier: 25, demolition: 10_000, firePercent: 85)
        case .rail:
            Rules(side: 1, unlock: 180, base: 500, multiplier: 10, demolition: 1_000, firePercent: 6)
        case .coalPlant:
            Rules(side: 4, unlock: 200, base: 100_000, multiplier: 5, demolition: 200_000, firePercent: 80)
        case .road:
            Rules(side: 1, unlock: 50, base: 100, multiplier: 25, demolition: 50, firePercent: 4)
        case .lightIndustry:
            Rules(side: 3, unlock: 160, base: 20_000, multiplier: 25, demolition: 20_000, firePercent: 70)
        case .university:
            Rules(side: 3, unlock: 150, base: 20_000, multiplier: 25, demolition: 20_000, firePercent: 40)
        case .commune:
            Rules(side: 4, unlock: 0, base: 1, multiplier: 2, demolition: 1_000, firePercent: 30)
        case .oreMine:
            Rules(side: 4, unlock: 0, base: 500, multiplier: 10, demolition: 500_000, firePercent: 0)
        case .landfill:
            Rules(side: 4, unlock: 0, base: 10_000, multiplier: 25, demolition: 1_000_000, firePercent: 50)
        case .port:
            Rules(side: 4, unlock: 35, base: 100_000, multiplier: 2, demolition: 1_000, firePercent: 50)
        case .heavyIndustry:
            Rules(side: 4, unlock: 170, base: 50_000, multiplier: 20, demolition: 70_000, firePercent: 80)
        case .park:
            Rules(side: 1, unlock: 2, base: 1_000, multiplier: 25, demolition: 1_000, firePercent: 1)
        case .recycling:
            Rules(side: 2, unlock: 232, base: 100_000, multiplier: 5, demolition: 1_000, firePercent: 10)
        case .water:
            Rules(side: 1, unlock: 0, base: 1_000_000, multiplier: 2, demolition: 1_000_000, firePercent: 0)
        case .healthCentre:
            Rules(side: 2, unlock: 110, base: 100_000, multiplier: 2, demolition: 1_000, firePercent: 2)
        case .rocketPad:
            Rules(side: 4, unlock: 750, base: 700_000, multiplier: 2, demolition: 1, firePercent: 0)
        case .windmill:
            Rules(side: 2, unlock: 30, base: 20_000, multiplier: 25, demolition: 1_000, firePercent: 10)
        case .monument:
            Rules(side: 2, unlock: 0, base: 10_000, multiplier: 25, demolition: 1_000_000, firePercent: 0)
        case .school:
            Rules(side: 2, unlock: 1, base: 10_000, multiplier: 25, demolition: 10_000, firePercent: 40)
        case .blacksmith:
            Rules(side: 2, unlock: 3, base: 5_000, multiplier: 25, demolition: 1_000, firePercent: 60)
        case .mill:
            Rules(side: 2, unlock: 25, base: 10_000, multiplier: 25, demolition: 1_000, firePercent: 60)
        case .pottery:
            Rules(side: 2, unlock: 0, base: 1_000, multiplier: 25, demolition: 1_000, firePercent: 50)
        case .fireStation:
            Rules(side: 2, unlock: 22, base: 20_000, multiplier: 10, demolition: 1_000, firePercent: 0)
        case .cricketPitch:
            Rules(side: 2, unlock: 12, base: 2_000, multiplier: 3, demolition: 1_000, firePercent: 20)
        case .residenceML:
            Rules(side: 3, unlock: 0, base: 2_000, multiplier: 25, demolition: 1_000, firePercent: 75)
        case .residenceHL:
            Rules(side: 3, unlock: 0, base: 4_000, multiplier: 25, demolition: 1_000, firePercent: 75)
        case .residenceLH:
            Rules(side: 3, unlock: 300, base: 800, multiplier: 25, demolition: 1_000, firePercent: 75)
        case .residenceMH:
            Rules(side: 3, unlock: 300, base: 1_600, multiplier: 25, demolition: 1_000, firePercent: 75)
        case .residenceHH:
            Rules(side: 3, unlock: 300, base: 3_200, multiplier: 25, demolition: 1_000, firePercent: 75)
        }
    }

    /// At least one production or service transaction uses direct market exchange.
    public var usesNearbyMarket: Bool {
        switch self {
        case .powerLine, .substation, .track, .road, .rail, .landfill, .port, .park, .water:
            false
        case .solarPlant, .residenceLL, .farm, .market, .coalMine, .coalPlant, .lightIndustry,
            .university, .commune, .oreMine, .heavyIndustry, .recycling, .healthCentre, .rocketPad,
            .windmill, .monument, .school, .blacksmith, .mill, .pottery, .fireStation, .cricketPitch,
            .residenceML, .residenceHL, .residenceLH, .residenceMH, .residenceHH:
            true
        }
    }

    public var isTransport: Bool { self == .track || self == .road || self == .rail }
    public var supportsDragRoute: Bool { isTransport || self == .powerLine || self == .park }
    /// Delivers power to nearby consumers. Both generations of windmill can do this.
    public var isProvider: Bool { self == .windmill || self == .substation }

    public var requiresCredit: Bool {
        switch self {
        case .solarPlant, .university, .park, .recycling, .rocketPad: true
        default: false
        }
    }

    public func price(at technology: Int) -> Int {
        // Preserve the single-precision operation order of get_group_cost.
        let base = Float(rules.base)
        return Int(base + base * (Float(rules.multiplier) * Float(technology)) / 1_000_000)
    }

    static let highTechResidences: Set<Self> = [.residenceLH, .residenceMH, .residenceHH]

    func isAvailable(at technology: Int, previouslyAvailable: Bool) -> Bool {
        let unlock = rules.unlock
        // The legacy housing picker checks high-tech housing separately, without hysteresis.
        let keepsAvailability = previouslyAvailable && !Self.highTechResidences.contains(self)
        let threshold = keepsAvailability ? unlock - unlock / 10 : unlock
        return technology >= threshold * 1_000
    }
}
