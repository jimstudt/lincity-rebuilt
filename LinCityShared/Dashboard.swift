import CitySimulation
import SwiftUI

enum Dashboard: String, CaseIterable, Codable {
    case resources = "Resources"
    case people = "People"

    case finance = "Finance"
    case operatingCosts = "Operating Costs"
    case economy = "Economy"
    case sustainability = "Sustainability"

    var symbol: String {
        switch self {
        case .resources: "chart.bar.xaxis"
        case .people: "person.2.fill"
        case .finance: "banknote"
        case .operatingCosts: "list.bullet.rectangle"
        case .economy: "chart.xyaxis.line"
        case .sustainability: "leaf"
        }
    }
}

struct ResourceReading: Identifiable {
    let id: String
    let current: Int
    let reference: Int?

    // Symmetric scale, including when the treasury crosses zero.
    var change: Double? {
        guard let reference else { return nil }
        let a = Double(current), b = Double(reference)
        return max(-1, min(1, (a - b) / max(1, abs(a), abs(b))))
    }

    static func readings(_ city: Simulation) -> [Self] {
        let month = city.history.last
        let markets = city.world.marketStock
        var readings = [
            Self(id: "Population", current: city.world.housedPopulation + city.populationPool,
                 reference: month?.closingPopulation),
            Self(id: "Technology", current: city.technology.level, reference: month?.closingTechnology)
        ]
        for resource in Commodity.allCases {
            readings.append(Self(id: resource.rawValue.capitalized, current: markets[resource],
                                 reference: month?.closingMarkets?[resource]))
        }
        readings.append(Self(id: "Treasury", current: city.treasury, reference: month?.closingTreasury))
        return readings
    }
}

struct DashboardContents: View {
    let panel: Dashboard
    let city: Simulation

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            switch panel {
            case .resources:
                ForEach(ResourceReading.readings(city)) { reading in
                    HStack(spacing: 5) {
                        Text(reading.id).frame(width: 71, alignment: .leading)
                        changeBar(reading.change)
                        value(reading.current.formatted()).frame(width: 94, alignment: .trailing)
                    }
                    .frame(height: 17)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(reading.id)
                    .accessibilityValue(comparison(reading))
                    .help(comparison(reading))
                }
                Text("Bars compare with last month’s end")
                    .font(.caption2).foregroundStyle(.secondary).padding(.top, 2)
            case .people:
                let housed = city.world.housedPopulation
                let total = housed + city.populationPool
                row("Population", total.formatted())
                row("Housed", housed.formatted() + "  " + percent(housed, total))
                row("Unhoused", city.populationPool.formatted())
                row("Shanty towns", city.world.shanties.count.formatted())
                row("Evacuated", city.flights.evacuated.formatted())
                Divider().padding(.vertical, 2)
                Text("Last completed month").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                let month = city.history.last
                row("Unemployed", month.map { percent($0.unemployedSum, $0.populationSum) } ?? "–")
                row("Unfed", month.map { percent($0.starvingSum, $0.populationSum) } ?? "–")
                row("Hunger & pollution deaths", month?.unnaturalDeaths.formatted() ?? "–")
            case .finance:
                let breakdown = FinancialBreakdown(year: city.lastYear)
                row("Treasury now", city.treasury.formatted())
                heading("Last year’s income")
                financialRows(breakdown.income)
                money("Total income", breakdown.year?.revenue)
                heading("Last year’s expenses")
                financialRows(breakdown.expenses)
                money("Total expenses", breakdown.year?.expenses)
            case .operatingCosts:
                let breakdown = FinancialBreakdown(year: city.lastYear)
                heading("Last year’s costs")
                financialRows(breakdown.operatingCosts)
                money("Total incl. interest", breakdown.operatingTotal)
            case .economy:
                EconomyTrend(history: city.history)
            case .sustainability:
                SustainabilityProgress(sustainability: city.sustainability, columns: 1)
            }
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.65)
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .frame(height: 17, alignment: .bottom)
            .accessibilityAddTraits(.isHeader)
    }

    private func financialRows(_ rows: [FinancialBreakdown.Row]) -> some View {
        ForEach(rows, id: \.label) { item in
            money(item.label, item.amount)
        }
    }

    private func money(_ label: String, _ amount: Int?) -> some View {
        row(label, amount?.formatted() ?? "–")
    }

    private func comparison(_ reading: ResourceReading) -> String {
        guard let reference = reading.reference else { return "\(reading.current.formatted()), no prior month" }
        return "\(reading.current.formatted()) now, \(reference.formatted()) last month"
    }

    private func percent(_ count: Int, _ total: Int) -> String {
        guard total > 0 else { return "–" }
        return (Double(count) / Double(total)).formatted(.percent.precision(.fractionLength(1)))
    }

    private func value(_ text: String) -> some View {
        Text(text).fontWeight(.semibold).layoutPriority(1)
    }

    private func row(_ label: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
            Spacer(minLength: 2)
            value(text)
        }.frame(height: 17).accessibilityElement(children: .combine)
    }

    private func changeBar(_ delta: Double?) -> some View {
        GeometryReader { proxy in
            let half = proxy.size.width / 2
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.14))
                if let delta, delta != 0 {
                    let length = min(half, max(2, half * abs(delta)))
                    Capsule().fill(delta > 0 ? Color.green : Color.red)
                        .frame(width: length)
                        .offset(x: delta > 0 ? half : half - length)
                }
                Rectangle().fill(.secondary).frame(width: 1).offset(x: half - 0.5)
            }
        }.frame(height: 7)
    }
}

private struct EconomyTrend: View {
    let history: [MonthlyStatistics]

    private enum Series: String, CaseIterable {
        case population = "Population"
        case unhoused = "Unhoused"
        case unemployment = "Unemployed"
        case starvation = "Starving"

        var color: Color {
            switch self {
            case .population: .primary
            case .unhoused: .cyan
            case .unemployment: .yellow
            case .starvation: .red
            }
        }

        var dash: [CGFloat] {
            switch self {
            case .population: []
            case .unhoused: [5, 2]
            case .unemployment: [2, 2]
            case .starvation: [7, 2, 2, 2]
            }
        }

        func count(_ month: MonthlyStatistics) -> Int {
            switch self {
            case .population: month.closingPopulation ?? Metric.residents.sample(month) + month.closingPool
            case .unhoused: month.closingPool
            case .unemployment: Metric.unemployed.sample(month)
            case .starvation: Metric.hungry.sample(month)
            }
        }
    }

    var body: some View {
        let months = CityReportTrendWindow(historyCount: history.count).months
        let series = Series.allCases
        let counts = series.map { line in months.map { line.count(history[$0]) } }
        let maximum = max(counts.joined().max() ?? 0, 1)

        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.07))
            if let first = months.first, let last = months.last {
                Canvas { context, size in
                    let top: CGFloat = 4
                    let height = size.height - 2 * top
                    for (line, values) in zip(series, counts) {
                        let points = values.enumerated().map { index, count in
                            let fraction = values.count == 1 ? 0.5 : CGFloat(index) / CGFloat(values.count - 1)
                            return CGPoint(x: 4 + (size.width - 8) * fraction,
                                           y: top + height * (1 - sqrt(CGFloat(count) / CGFloat(maximum))))
                        }
                        guard let start = points.first else { continue }
                        if points.count == 1 {
                            context.fill(Path(ellipseIn: CGRect(x: start.x - 2, y: start.y - 2, width: 4, height: 4)),
                                         with: .color(line.color))
                        } else {
                            let path = Path { path in
                                path.addLines(points)
                            }
                            context.stroke(path, with: .color(line.color),
                                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: line.dash))
                        }
                    }
                }
                .accessibilityLabel("Economy trends from \(reportMonthLabel(first)) to \(reportMonthLabel(last)), square-root scale")
            } else {
                Text("History starts at month-end").foregroundStyle(.secondary)
            }
        }
        .frame(height: 82)

        HStack {
            Text(months.first.map(reportMonthLabel) ?? " ")
            Spacer()
            if months.count > 1 { Text(months.last.map(reportMonthLabel) ?? "") }
        }
        .font(.caption2).foregroundStyle(.secondary)
        .frame(height: 13)

        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 3) {
            ForEach(series, id: \.self) { line in
                HStack(spacing: 3) {
                    Canvas { context, size in
                        let path = Path { $0.addLines([CGPoint(x: 0, y: 3), CGPoint(x: size.width, y: 3)]) }
                        context.stroke(path, with: .color(line.color), style: StrokeStyle(lineWidth: 1.5, dash: line.dash))
                    }.frame(width: 13, height: 6)
                    Text(line.rawValue)
                    Spacer(minLength: 0)
                    Text(history.last.map { line.count($0).formatted() } ?? "–").fontWeight(.semibold)
                }.accessibilityElement(children: .combine)
            }
        }.font(.caption2)

        Text("Last completed month · Square-root scale")
            .font(.caption2).foregroundStyle(.secondary)
    }
}
