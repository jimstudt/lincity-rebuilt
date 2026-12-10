import CitySimulation
import SwiftUI

struct InspectionActivity {
    let title: String
    let basis: String
    let fraction: Double

    var value: String { fraction.formatted(.percent.precision(.fractionLength(0...1))) }

    init?(_ building: Building) {
        let month = Simulation.daysPerMonth
        let maximum: Int
        switch building.kind {
        case .farm:
            maximum = Simulation.daysPerYear
            basis = "Days delivering food"
        case .commune:
            // Coal, ore and waste each day, plus steel every tenth day.
            maximum = 3 * month + month / 10
            basis = "Successful exchanges"
        case .pottery, .mill:
            maximum = month
            basis = "Days making goods"
        case .blacksmith:
            maximum = month
            basis = "Days shipping goods"
        case .recycling:
            maximum = month
            basis = "Days processing waste"
        case .university:
            maximum = month
            basis = "Research at full intake"
        case .school:
            // Four days of full labor deliveries supply one research batch.
            maximum = month / 4
            basis = "Sustained research rate"
        case .monument:
            maximum = (month + 2) / 3
            basis = "Research every third day"
        case .lightIndustry:
            // Stored activity uses 1,800 goods/day at full production with steel and power.
            maximum = 100
            basis = "Max goods with steel and power"
        case .heavyIndustry:
            maximum = 100
            basis = "Maximum steel output"
        case .landfill:
            guard let rail = BuildingKind.rail.capacity else { return nil }
            maximum = month * building.transportLoadingPositions.count * (rail.waste / 10)
            basis = "Two full rail feeds"
        default:
            return nil
        }
        title = building.kind == .farm ? "Activity Last Year" : "Activity Last Month"
        fraction = min(1, Double(building.previousActivity) / Double(maximum))
    }
}

struct InspectionActivityBar: View {
    let activity: InspectionActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(activity.title).font(.caption.weight(.semibold))
            GeometryReader { geometry in
                Capsule()
                    .fill(activity.fraction > 0.9 ? Color.green : Color.yellow)
                    .frame(width: geometry.size.width * activity.fraction)
            }
            .frame(height: 19)
            .background(.black.opacity(0.15), in: .capsule)
            .overlay {
                Text(activity.value)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .background(.black.opacity(0.75), in: .capsule)
            }
            Text(activity.basis).font(.caption2).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(minWidth: 138, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(activity.title)
        .accessibilityValue("\(activity.value). \(activity.basis)")
    }
}

enum InspectionInventorySection: String {
    case inventory = "Inventory"
    case inputs = "Inputs"
    case outputs = "Outputs"
}

extension BuildingKind {
    var hiresForEachOperation: Bool {
        switch self {
        case .farm, .blacksmith, .mill, .windmill, .solarPlant, .oreMine, .recycling, .heavyIndustry: true
        default: false
        }
    }

    var inspectionInventory: [(section: InspectionInventorySection, resources: [Commodity])] {
        switch self {
        case .track, .road, .rail, .market: [(.inventory, Commodity.allCases)]
        case .school, .university, .healthCentre, .fireStation, .cricketPitch: [(.inputs, [.jobs, .goods])]
        case .coalPlant: [(.inputs, [.jobs, .coal])]
        case .coalMine: [(.inputs, [.jobs]), (.outputs, [.coal])]
        case .farm, .windmill, .solarPlant: [(.inputs, [.jobs])]
        case .oreMine: [(.inputs, [.jobs]), (.outputs, [.ore])]
        case .landfill: [(.inventory, [.waste])]
        case .recycling: [(.inputs, [.jobs, .waste]), (.outputs, [.ore])]
        case .lightIndustry: [(.inputs, [.jobs, .ore, .steel]), (.outputs, [.goods])]
        case .heavyIndustry: [(.inputs, [.jobs, .coal, .ore]), (.outputs, [.steel])]
        case .pottery: [(.inputs, [.jobs, .coal, .ore]), (.outputs, [.goods])]
        case .blacksmith: [(.inputs, [.jobs, .coal, .steel]), (.outputs, [.goods])]
        case .mill: [(.inputs, [.jobs, .food, .coal]), (.outputs, [.goods])]
        case .monument: [(.inputs, [.jobs])]
        case .rocketPad: [(.inputs, [.jobs, .goods, .steel])]
        default: []
        }
    }
}
