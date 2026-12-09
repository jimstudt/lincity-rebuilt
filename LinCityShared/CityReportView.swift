import Charts
import CitySimulation
import SwiftUI

struct CityReportView: View {
    let city: Simulation
    let cityName: String
    var refresh: (() -> Void)? = nil
    var close: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("City Report").font(.title2.bold())
                    Text("\(cityName)  ·  As of \(city.day.cityDate)")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if let refresh {
                    Button("Refresh", systemImage: "arrow.clockwise", action: refresh)
                        .accessibilityIdentifier("report.refresh")
                }
                if let close {
                    Button("Done", action: close)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityLabel("Close City Report")
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            Divider()
            GeometryReader { proxy in
                ScrollView {
                    CityReportContent(
                        city: city, width: min(max(proxy.size.width - 48, 1), 1250)
                    )
                        .padding(.horizontal, 24).padding(.vertical, 24)
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("report.document")
            }
        }
        .background(.background)
    }
}

struct CityReportContent: View {
    let city: Simulation
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            summary
            lifetimeStatistics
            trends
            finances
            sustainability
            buildingCensus
        }
        .frame(width: width)
        .monospacedDigit()
    }

    private var summary: some View {
        let values = [
            ("Housed", city.world.housedPopulation), ("Unhoused", city.populationPool),
            ("Unfed", city.world.unfedPopulation), ("Technology", city.technology.level),
            ("Treasury", city.treasury),
            ("Evacuated", city.flights.evacuated),
        ]
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Current figures")
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: width >= 650 ? 6 : 3),
                spacing: 8
            ) {
                ForEach(values, id: \.0) { label, value in
                    readout(label, value)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .reportCard()
                }
            }
        }
    }

    private var lifetimeStatistics: some View {
        let population = city.population
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Lifetime statistics")
            LazyVGrid(columns: reportColumns(minimum: 245), alignment: .leading, spacing: 12) {
                statisticsCard("Population and employment", rows: [
                    ("Peak population", city.history.isEmpty ? "–" : population.peak.formatted()),
                    ("Births", population.births.formatted()),
                    ("Unemployment (person-days)", population.unemployedDays.formatted()),
                ], note: "Peak population is recorded at month-end from the average housed population and the unhoused count.")
                statisticsCard("Deaths by cause", rows: [
                    ("Natural causes", population.naturalDeaths.formatted()),
                    ("Starvation", population.starvationDeaths.formatted()),
                    ("Pollution", population.pollutionDeaths.formatted()),
                    ("Total deaths", (population.naturalDeaths + population.starvationDeaths + population.pollutionDeaths).formatted()),
                ])
                statisticsCard("Technology and spaceflight", rows: [
                    ("Highest technology", city.technology.peak.formatted()),
                    ("Rocket attempts", city.flights.attempts.formatted()),
                    ("Consecutive successes", city.flights.consecutiveSuccesses.formatted()),
                ])
            }
        }
    }

    private var buildingCensus: some View {
        let counts = BuildingCensus(world: city.world)
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Building census")
            Text("Current buildings and infrastructure. Transport and power lines are counted by tile.")
                .foregroundStyle(.secondary)
            LazyVGrid(columns: reportColumns(minimum: 245), alignment: .leading, spacing: 12) {
                ForEach(BuildingKind.categories, id: \.title) { category in
                    let rows = category.kinds.filter { $0 != .water }.map {
                        ($0.title, (counts.byKind[$0] ?? 0).formatted())
                    }
                    statisticsCard(category.title, rows: category.title == "Housing"
                                   ? rows + [("Shanty towns", counts.shanties.formatted())]
                                   : rows)
                }
            }
        }
    }

    private func reportColumns(minimum: CGFloat) -> [GridItem] {
        [GridItem(.adaptive(minimum: min(width, minimum)), spacing: 12, alignment: .top)]
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
    }

    private func statisticsCard(_ title: String, rows: [(String, String)], note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(rows, id: \.0) { label, value in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(label)
                    Spacer(minLength: 0)
                    Text(value).fontWeight(.semibold).layoutPriority(1)
                }
                .accessibilityElement(children: .combine)
            }
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .reportCard()
    }

    private var trends: some View {
        let window = CityReportTrendWindow(historyCount: city.history.count)
        let months = window.months
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Monthly trends")
            if let last = months.last {
                Text("Chart values · Last completed month (\(reportMonthLabel(last)))")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text(months.isEmpty
                 ? "History starts at the first month close."
                 : "Treasury, technology and unhoused are month-end counts. Other trends are monthly averages. Market stock figures are approximate.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: reportColumns(minimum: 260), spacing: 12) {
                ForEach(Metric.allCases, id: \.self) { metric in
                    TrendCard(metric: metric, window: window, history: city.history, height: 146)
                }
            }
        }
    }

    private var finances: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Last completed year’s finances")
            if let year = city.lastYear {
                let breakdown = FinancialBreakdown(year: year)
                let net = year.revenue - year.expenses
                LazyVGrid(columns: reportColumns(minimum: 150), spacing: 12) {
                    readout("Total income", year.revenue).frame(maxWidth: .infinity, alignment: .leading)
                    readout("Total expenses", year.expenses).frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Net income").font(.caption).foregroundStyle(.secondary)
                        Text((net > 0 ? "+" : "") + net.formatted())
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(net < 0 ? Color.red : .primary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16).reportCard()

                LazyVGrid(columns: reportColumns(minimum: 245), alignment: .leading, spacing: 12) {
                    financialCard("Income", rows: breakdown.income)
                    financialCard("Expenses", rows: breakdown.expenses)
                    financialCard("Operating costs", rows: breakdown.operatingCosts
                                  + [("Total incl. interest", breakdown.operatingTotal)])
                }
            } else {
                Text("Available after the first year closes.").foregroundStyle(.secondary)
            }
        }
    }

    private func financialCard(_ title: String, rows: [FinancialBreakdown.Row]) -> some View {
        statisticsCard(title, rows: rows.map { ($0.label, $0.amount?.formatted() ?? "–") })
    }

    private var sustainability: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Sustainability").font(.headline)
            SustainabilityProgress(sustainability: city.sustainability, columns: 2)
        }
        .padding(12).reportCard()
    }

    private func readout(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value.formatted()).font(.subheadline.weight(.semibold))
        }
    }
}

struct BuildingCensus {
    let byKind: [BuildingKind: Int]
    let shanties: Int

    init(world: World) {
        var counts: [BuildingKind: Int] = [:]
        for building in world.buildings.values {
            counts[building.kind, default: 0] += 1
        }
        byKind = counts
        shanties = world.shanties.count
    }
}

struct SustainabilityProgress: View {
    let sustainability: Sustainability
    let columns: Int

    var body: some View {
        let s = sustainability
        let goals = [
            ("No extraction", s.extractionFreeYears, 180), ("No trade", s.tradeFreeYears, 180),
            ("Stable treasury", s.stableMoneyYears, 60), ("Stable population", s.stablePopulationYears, 60),
            ("Stable technology", s.stableTechnologyYears, 120), ("Fire coverage", s.fireCoverageYears, 60),
        ]
        return VStack(alignment: .leading, spacing: 7) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: columns), spacing: 8) {
                ForEach(goals, id: \.0) { title, years, goal in
                    VStack(alignment: .leading, spacing: 4) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 4) {
                                Text(title)
                                Spacer(minLength: 0)
                                Text("\(years)/\(goal) yr").foregroundStyle(.secondary)
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                Text(title)
                                Text("\(years)/\(goal) yr").foregroundStyle(.secondary)
                            }
                        }
                        .font(.caption)
                        GeometryReader { track in
                            Capsule().fill(.primary.opacity(0.12))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(.green)
                                        .frame(width: track.size.width * Double(min(years, goal)) / Double(goal))
                                }
                        }.frame(height: 4)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityValue("\(years) of \(goal) years")
                }
            }
            Text(columns == 1
                 ? "Missed goals reset their streaks."
                 : "A year outside a goal’s limits resets its streak. See Help for thresholds.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct CityReportTrendWindow {
    let months: Range<Int>

    init(historyCount: Int) {
        months = max(0, historyCount - 120)..<historyCount
    }

    var domain: ClosedRange<Int>? {
        guard let first = months.first, let last = months.last else { return nil }
        return first == last ? (first - 1)...(last + 1) : first...last
    }
}

struct TrendCard: View {
    @Environment(\.locale) private var locale
    let metric: Metric
    let window: CityReportTrendWindow
    let history: [MonthlyStatistics]
    let height: CGFloat

    private var tint: Color {
        switch metric {
        case .residents, .unhoused, .hungry, .unemployed: .teal
        case .technology, .treasury: .indigo
        default: .orange
        }
    }

    var body: some View {
        let title = metric.rawValue.capitalized
        let months = window.months
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if let i = months.last {
                    let value = metric.sample(history[i]).formatted()
                    Text(value)
                        .font(.caption.weight(.semibold))
                        .accessibilityLabel("\(title) in \(reportMonthLabel(i)), last completed month")
                        .accessibilityValue(value)
                }
            }
            if let domain = window.domain {
                Chart(months, id: \.self) { i in
                    let month = PlottableValue.value("Month", i)
                    let value = PlottableValue.value(title, metric.sample(history[i]))
                    if months.count == 1 {
                        PointMark(x: month, y: value).foregroundStyle(tint)
                    } else {
                        LineMark(x: month, y: value).foregroundStyle(tint)
                    }
                }
                .chartXScale(domain: domain)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 2)) { tick in
                        AxisGridLine()
                        AxisTick()
                        if let value = tick.as(Double.self) ?? tick.as(Int.self).map(Double.init) {
                            AxisValueLabel { Text(reportAxisLabel(value, locale: locale)) }
                        }
                    }
                }
                .accessibilityLabel("\(title) monthly history")
                if let first = months.first, let last = months.last {
                    HStack {
                        Text(reportMonthLabel(first))
                        Spacer()
                        if last != first { Text(reportMonthLabel(last)) }
                    }
                    .font(.caption2).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                }
            } else {
                Divider().frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: months.isEmpty ? min(height, 72) : height)
        .padding(12)
        .reportCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("report.trend." + metric.rawValue)
    }

}

func reportAxisLabel(_ value: Double, locale: Locale) -> String {
    let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1)).locale(locale)
    switch abs(value) {
    case 1_000_000_000...: return (value / 1_000_000_000).formatted(format) + "B"
    case 1_000_000...: return (value / 1_000_000).formatted(format) + "M"
    default: return value.formatted(format)
    }
}

func reportMonthLabel(_ month: Int) -> String {
    "Y\(month / 12 + 1) M\(month % 12 + 1)"
}

private extension View {
    func reportCard() -> some View {
        self.background(.primary.opacity(0.055), in: .rect(cornerRadius: 10))
    }
}
