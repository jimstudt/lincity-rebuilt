import Charts
import CitySimulation
import SwiftUI

extension SimulationClock {
    func speedMultiplierLabel(for speed: Speed) -> String {
        let ratio = yearDuration(for: .slow) / yearDuration(for: speed)
        return ratio.formatted(.number.precision(.significantDigits(1...3))) + "×"
    }
}

struct CityStatus: View {
    let city: Simulation
    let showsUnhousedWarning: Bool

    var body: some View {
        HStack(spacing: 18) {
            Label {
                CityStatusDate(day: city.day)
            } icon: {
                Image(systemName: "calendar")
            }
            Label(city.treasury.formatted(), systemImage: "banknote")
                .foregroundStyle(city.treasury < 0 ? Color.red : .primary)
            HStack(spacing: 6) {
                Label((city.world.housedPopulation + city.populationPool).formatted(), systemImage: "person.2.fill")
                let hasFire = city.world.hasActiveFire
                Image(systemName: "flame.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(hasFire ? Color.red : Color.gray)
                    .frame(width: 32, height: 32)
                    .accessibilityLabel("Fire warning")
                    .accessibilityValue(hasFire ? "Active" : "Clear")
                ForEach(PopulationWarning.allCases, id: \.self) { warning in
                    let count = warning.count(in: city)
                    PopulationWarningButton(
                        warning: warning, city: city, count: count,
                        isActive: warning == .unhoused ? showsUnhousedWarning : count > 0
                    )
                }
            }
        }
        .monospacedDigit()
        // Size the lozenge from the full row so growing counts stay on one line.
        .lineLimit(1)
        .fixedSize()
    }
}

struct CityStatusDate: View {
    let day: Int

    var body: some View {
        let year = day / Simulation.daysPerYear + 1
        let lastMonth = Simulation.daysPerYear / Simulation.daysPerMonth
        ZStack(alignment: .leading) {
            Text("Y\(year) · M\(lastMonth) · D\(Simulation.daysPerMonth)")
                .hidden()
                .accessibilityHidden(true)
            Text(day.cityDate)
        }
        .monospacedDigit()
        .fixedSize()
    }
}

enum PopulationWarning: CaseIterable {
    case unhoused, unfed

    var title: String {
        self == .unhoused ? "Unhoused residents" : "Unfed residents"
    }

    func count(in city: Simulation) -> Int {
        self == .unhoused ? city.populationPool : city.world.unfedPopulation
    }

    struct Sample: Identifiable {
        var id: Int { day }
        let day: Int
        let count: Int
    }

    func months(in city: Simulation) -> [Sample] {
        let metric: Metric = self == .unhoused ? .unhoused : .hungry
        return city.history.indices.suffix(24).map { index in
            Sample(day: (index + 1) * Simulation.daysPerMonth - 1, count: metric.sample(city.history[index]))
        }
    }

    var chartCaption: String {
        self == .unhoused ? "Month-end counts. Orange dot shows today."
            : "Monthly averages. Orange dot shows today."
    }
}

private struct PopulationWarningButton: View {
    let warning: PopulationWarning
    let city: Simulation
    let count: Int
    let isActive: Bool
    @State private var showingHistory = false

    var body: some View {
        Button {
            showingHistory.toggle()
        } label: {
            Image(systemName: "triangle.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(isActive ? Color.yellow : Color.gray)
                .overlay(alignment: .bottom) {
                    Group {
                        switch warning {
                        case .unhoused:
                            Image(systemName: "house.fill").font(.system(size: 9, weight: .semibold))
                        case .unfed:
                            WheatSheaf().fill().frame(width: 9, height: 10)
                        }
                    }
                    .foregroundStyle(Color.black.opacity(0.85))
                    .padding(.bottom, 3)
                }
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isActive)
        .onChange(of: isActive) { _, active in
            if !active { showingHistory = false }
        }
        .accessibilityLabel(warning.title)
        .accessibilityValue(count.formatted())
        .accessibilityHint("Shows the current count and recent history")
        .help("\(warning.title): \(count.formatted())")
        .popover(isPresented: $showingHistory, arrowEdge: .top) {
            PopulationWarningHistory(warning: warning, city: city, count: count)
                #if os(iOS)
                    .presentationCompactAdaptation(.popover)
                #endif
        }
    }
}

private struct PopulationWarningHistory: View {
    let warning: PopulationWarning
    let city: Simulation
    let count: Int

    var body: some View {
        let months = warning.months(in: city)
        VStack(alignment: .leading, spacing: 10) {
            Text(warning.title).font(.headline)
            Text("\(count.formatted()) now")
                .font(.title2.weight(.semibold).monospacedDigit())
                .accessibilityIdentifier("populationWarning.current")
            Chart {
                ForEach(months) { sample in
                    LineMark(x: .value("Day", sample.day), y: .value("Residents", sample.count))
                        .foregroundStyle(.secondary)
                        .symbol(.circle)
                }
                PointMark(x: .value("Day", city.day), y: .value("Residents", count))
                    .foregroundStyle(.orange)
                    .symbolSize(55)
                    .accessibilityLabel("Today")
                    .accessibilityValue(count.formatted())
            }
            .chartXScale(domain: chartDomain(months: months))
            .chartYScale(domain: .automatic(includesZero: true))
            .chartXAxis {
                AxisMarks(values: axisDays(months: months)) { value in
                    AxisGridLine()
                    if let day = value.as(Int.self) {
                        AxisValueLabel { Text(months.isEmpty ? "Today" : monthLabel(at: day)) }
                    }
                }
            }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
            .frame(height: 105)
            .accessibilityIdentifier("populationWarning.chart")
            Text(months.isEmpty ? "Monthly history starts at the first month close." : warning.chartCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 268)
    }

    private func chartDomain(months: [PopulationWarning.Sample]) -> ClosedRange<Int> {
        guard let first = months.first else { return (city.day - 1)...(city.day + 1) }
        let padding = max(5, (city.day - first.day) / 16)
        return (first.day - padding)...(city.day + padding)
    }

    private func axisDays(months: [PopulationWarning.Sample]) -> [Int] {
        guard let first = months.first, let last = months.last else { return [city.day] }
        if months.count == 1 { return [first.day] }
        if months.count < 6 { return [first.day, last.day] }
        return [first.day, months[months.count / 2].day, last.day]
    }

    private func monthLabel(at day: Int) -> String {
        "Y\(day / Simulation.daysPerYear + 1) M\(day / Simulation.daysPerMonth % 12 + 1)"
    }
}

/// A vertical wheat ear with three pairs of kernels and a short stem.
private nonisolated struct WheatSheaf: Shape {
    func path(in rect: CGRect) -> Path {
        let width = rect.width
        let height = rect.height
        let stemWidth = width * 0.12
        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: rect.midX - stemWidth / 2, y: rect.minY + height * 0.15,
                       width: stemWidth, height: height * 0.85),
            cornerSize: CGSize(width: stemWidth / 2, height: stemWidth / 2)
        )
        path.addEllipse(in: CGRect(x: rect.midX - width * 0.12, y: rect.minY,
                                   width: width * 0.24, height: height * 0.23))
        for row in 0..<3 {
            let y = rect.minY + height * (0.19 + CGFloat(row) * 0.22)
            for direction: CGFloat in [-1, 1] {
                let tip = CGPoint(x: rect.midX + direction * width * 0.48, y: y)
                let joint = CGPoint(x: rect.midX, y: y + height * 0.22)
                path.move(to: tip)
                path.addQuadCurve(to: joint, control: CGPoint(x: rect.midX, y: y + height * 0.015))
                path.addQuadCurve(to: tip, control: CGPoint(x: tip.x, y: y + height * 0.20))
                path.closeSubpath()
            }
        }
        return path
    }
}
