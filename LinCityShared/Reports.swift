import Charts
import CitySimulation
import SwiftUI

struct SiteDetails: View {
    let game: Game
    let point: Position
    var city: Simulation { game.city }
    private var wideCount: String { Int(Int32.max).formatted() }

    var body: some View {
        if let cell = city.world.cell(at: point) {
            let building = city.world.building(at: point)
            let originCell = building.flatMap { city.world.cell(at: $0.origin) } ?? cell
            let coverage = originCell.coverage
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let building { TileIcon(kind: building.kind, tileSet: game.tileSetChoice) }
                    Text(building?.kind.title ?? terrainName(cell.terrain)).font(.headline)
                    Spacer()
                    if let building, let activity = InspectionActivity(building) {
                        InspectionActivityBar(activity: activity)
                    }
                }
                if let building, let rating = productionRating(for: building) {
                    VStack(alignment: .leading, spacing: 4) {
                        singleLineDetail(Text("Technology at construction"),
                                         value: building.constructionTechnology.formatted(), reserving: wideCount,
                                         wrapLabel: true)
                        singleLineDetail(Text(rating.label), value: rating.value, reserving: rating.value, wrapLabel: true)
                    }
                    Divider()
                }
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let building { buildingDetails(building) }
                        let pollution = building?.kind.isResidence == true ? originCell.pollution : cell.pollution
                        singleLineDetail(Text("Pollution"), value: pollution.formatted(), reserving: wideCount)
                        if let coal = city.world.surveyedCoal(at: point) {
                            singleLineDetail(Text("Coal"), value: coal.formatted(), reserving: 199_980.formatted())
                        }
                        if cell.wasLandfill { Text("Former landfill site") }
                        Label("Fire protection", systemImage: coverage.contains(.fire) ? "checkmark.circle.fill" : "minus.circle")
                        Label("Health", systemImage: coverage.contains(.health) ? "checkmark.circle.fill" : "minus.circle")
                        Label("Cricket", systemImage: coverage.contains(.cricket) ? "checkmark.circle.fill" : "minus.circle")
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if let building {
                        inventoryDetails(for: building)
                    } else if case .shanty(let origin) = cell.terrain {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Inputs").fontWeight(.semibold)
                            availableJobs(at: origin)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if building?.kind == .lightIndustry {
                    Divider()
                    goodsBatchTable(building?.previousGoodsBatches)
                }
                if building?.kind == .heavyIndustry {
                    Divider()
                    steelBatchTable(building?.previousSteelBatches)
                }
                if let action = game.siteAction(at: point) {
                    #if os(iOS)
                        let input = "Tap"
                    #else
                        let input = "Click"
                    #endif
                    Text(action == .trade ? "\(input) to configure trade" : "\(input) to review launch")
                        .foregroundStyle(.secondary)
                }
                switch building?.kind {
                case .market:
                    Text("Red buildings can trade with this market.").foregroundStyle(.secondary)
                case .fireStation:
                    Text("When supplied, the station protects buildings shown in red.").foregroundStyle(.secondary)
                case .healthCentre, .cricketPitch:
                    Text("When supplied, this service benefits homes shown in red.").foregroundStyle(.secondary)
                case .substation:
                    Text("Red buildings can draw power here when the grid has supply.").foregroundStyle(.secondary)
                case .windmill:
                    Text(building?.isLocalWindmill == true
                         ? "Red buildings can draw power here when the windmill is running."
                         : "Supplies the red buildings directly and can feed the grid. Industry draws grid power through substations.")
                        .foregroundStyle(.secondary)
                default:
                    EmptyView()
                }
            }
            .font(.subheadline)
            .labeledContentStyle(InspectionValueStyle())
        }
    }

    private func goodsBatchTable(_ counts: GoodsBatchCounts?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Goods Batches Last Month").fontWeight(.semibold)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 3) {
                GridRow {
                    Text("Inputs")
                    Text("Goods / batch").gridColumnAlignment(.trailing)
                    Text("Batches").gridColumnAlignment(.trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(GoodsBatch.allCases, id: \.self) { batch in
                    GridRow {
                        Text(batchInputs(batch))
                        Text(batch.rawValue.formatted()).monospacedDigit().fixedSize()
                        singleLineValue(counts.map { $0[batch].formatted() }, reserving: Simulation.daysPerMonth.formatted())
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private func batchInputs(_ batch: GoodsBatch) -> String {
        switch batch {
        case .oreOnly: "Ore only"
        case .steel: "Ore + steel"
        case .power: "Ore + power"
        case .steelAndPower: "Ore + steel + power"
        }
    }

    private func steelBatchTable(_ report: SteelBatchReport?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Steel Batches Last Month").fontWeight(.semibold)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 3) {
                GridRow {
                    Text("Fuel")
                    Text("Batches").gridColumnAlignment(.trailing)
                    Text("Steel made").gridColumnAlignment(.trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ForEach(SteelBatchFuel.allCases, id: \.self) { fuel in
                    GridRow {
                        Text(steelFuelName(fuel))
                        singleLineValue(report.map { $0[fuel].batches.formatted() }, reserving: Simulation.daysPerMonth.formatted())
                            .monospacedDigit()
                        singleLineValue(report.map { $0[fuel].steel.formatted() }, reserving: 9_999.formatted())
                            .monospacedDigit()
                    }
                }
            }
            Text("Ore and jobs set the batch size. Unfueled batches yield at most one fifth as much steel.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func steelFuelName(_ fuel: SteelBatchFuel) -> String {
        switch fuel {
        case .grid: "Grid power"
        case .coal: "Coal"
        case .unfueled: "Unfueled"
        }
    }

    @ViewBuilder private func inventoryDetails(for building: Building) -> some View {
        let sections = building.kind.inspectionInventory
        if !sections.isEmpty || building.trade != nil {
            VStack(alignment: .leading, spacing: 4) {
                let capacity = building.kind.capacity
                ForEach(sections.indices, id: \.self) { index in
                    if index > 0 { Divider() }
                    let section = sections[index]
                    Text(capacity == nil ? section.section.rawValue : "Inventory / capacity")
                        .fontWeight(.semibold)
                    ForEach(section.resources, id: \.self) { resource in
                        if resource == .jobs && building.kind.hiresForEachOperation {
                            availableJobs(at: building.origin)
                        } else {
                            // The forge buys steel as it uses it, so show its reachable supply.
                            let isForgeSteel = building.kind == .blacksmith && resource == .steel
                            let stock = isForgeSteel ? city.blacksmithSteelAvailable(at: building.origin)
                                : building.inventory[resource]
                            let name = isForgeSteel ? "Steel available" : resource.rawValue.capitalized
                            let limit = capacity.map { " / " + $0[resource].formatted() } ?? ""
                            // Saved inventories can include over-capacity stock up to Int32.max.
                            singleLineDetail(Text(name), value: stock.formatted() + limit, reserving: wideCount + limit)
                        }
                    }
                }
                if let trade = building.trade {
                    portTradeRows("Imports", amounts: trade.current.imports)
                    Divider()
                    portTradeRows("Exports", amounts: trade.current.exports)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func availableJobs(at origin: Position) -> some View {
        singleLineDetail(Text("Jobs available"), value: city.jobsAvailable(at: origin).formatted(), reserving: wideCount)
            .help("The largest single labor request nearby markets or adjacent transport can fill right now.")
    }

    private func portTradeRows(_ title: String, amounts: [Commodity: Int]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fontWeight(.semibold)
            ForEach(Commodity.portOptions, id: \.self) { resource in
                singleLineDetail(Text(resource.rawValue.capitalized),
                                 value: amounts[resource, default: 0].formatted(), reserving: wideCount)
            }
        }
    }

    private func productionRating(for building: Building) -> (label: String, value: String)? {
        switch building.kind {
        case .farm:
            ("Yield with power and full crew", "\(building.fullCrewPoweredFarmOutput.formatted()) food/day")
        case .windmill, .coalPlant, .solarPlant:
            ("Rated power output", "\(building.ratedOutput.formatted()) power/day")
        case .recycling:
            ("Recycling yield", "\(building.recycledOrePerBatch.formatted()) ore per \(Building.recyclingWastePerBatch.formatted()) waste")
        default:
            nil
        }
    }

    private func terrainName(_ terrain: Cell.Terrain) -> String {
        if case .shanty = terrain { return "Shanty" }
        if case .fire = terrain { return "Fire" }
        return String(describing: terrain).capitalized
    }

    @ViewBuilder private func buildingDetails(_ building: Building) -> some View {
        if let rocket = building.rocket {
            ProgressView(value: Double(rocket.progress), total: 100) {
                singleLineValue("Rocket \(rocket.progress)%", reserving: "Rocket 100%", alignment: .leading)
                    .monospacedDigit()
            }
            if rocket.hasFlown { Text("Launched") }
        }
        if building.kind == .monument {
            let jobs = building.inventory.jobs
            let constructionJobs = BuildingKind.monumentConstructionJobs
            if jobs >= constructionJobs {
                Text("Completed")
            } else {
                ProgressView("Construction", value: Double(jobs), total: Double(constructionJobs))
            }
        }
        if let occupancy = HousingOccupancy(building), let band = city.starvationBand(at: building.origin) {
            let threshold = occupancy.threshold.formatted()
            singleLineDetail(Text("Residents / threshold"), value: "\(occupancy.population.formatted()) / \(threshold)",
                             reserving: "\(wideCount) / \(threshold)")
            LabeledContent("Food", value: building.isFed ? "Fed" : "Hungry")
            if band != .healthy, let day = building.lastStarvationDay {
                singleLineValue("Last hungry \(city.day - day) days ago", reserving: "Last hungry 99 days ago",
                                alignment: .leading)
                    .monospacedDigit()
            }
            LabeledContent("Employment", value: building.isEmployed ? "Employed" : "Unemployed")
            LabeledContent("Electricity", value: building.isPowered ? "Powered" : building.hadPower ? "Power lost" : "Unpowered")
            if game.layer == .housing {
                let eligible = occupancy.population > 0 && building.isFed && building.isEmployed
                singleLineDetail(Text("Daily birth roll"),
                                 value: eligible ? "1 in \(building.birthRollDenominator.formatted())" : "Ineligible",
                                 reserving: "1 in \(2_100.formatted())")
                LabeledContent("Goods", value: building.hadHouseholdGoods.map { $0 ? "Available" : "Unavailable" } ?? "Unknown")
            }
        } else {
            if building.kind == .lightIndustry {
                LabeledContent("Power", value: building.isPowered ? "Powered" : "–")
                singleLineDetail(Text("Last goods batch"), value: building.lastGoodsBatch?.formatted(),
                                 reserving: GoodsBatch.steelAndPower.rawValue.formatted())
            }
            if building.kind == .heavyIndustry {
                singleLineDetail(Text("Last steel batch"), value: building.lastSteelBatch?.steel.formatted(),
                                 reserving: 99.formatted())
                singleLineDetail(Text("Last batch fuel"), value: building.lastSteelBatch.map { steelFuelName($0.fuel) },
                                 reserving: steelFuelName(.grid))
            }
            if let inputs = building.kind.serviceCoverageInputs {
                let ready = building.inventory.jobs >= inputs.jobs && building.inventory.goods >= inputs.goods
                singleLineDetail(Text("Next coverage check"), value: city.nextCoverageDay.cityDate,
                                 reserving: "Y9999 · M12 · D100", wrapLabel: true)
                LabeledContent("Supplies for next check", value: ready ? "Ready" : "Short")
                let jobs = inputs.jobs.formatted()
                let goods = inputs.goods.formatted()
                singleLineDetail(Text("Jobs per check"), value: jobs, reserving: jobs)
                    .foregroundStyle(.secondary)
                singleLineDetail(Text("Goods per check"), value: goods, reserving: goods)
                    .foregroundStyle(.secondary)
            }
            if let reserve = building.remainingReserve {
                singleLineDetail(Text("Reserves"), value: reserve.formatted(), reserving: wideCount)
            }
            if let grid = city.power.grid(at: building.origin) {
                LabeledContent("Grid", value: String(describing: grid.status).capitalized)
                singleLineDetail(Text("Generation"), value: building.generation.formatted(), reserving: wideCount)
                singleLineDetail(Text("Delivered"), value: city.power.delivered[building.origin, default: 0].formatted(),
                                 reserving: wideCount)
                singleLineDetail(Text("Grid remaining"), value: grid.remaining.formatted(), reserving: wideCount)
            }
        }
        Divider()
    }

    private func singleLineDetail(_ label: Text, value: String?, reserving sample: String,
                                  wrapLabel: Bool = false) -> some View {
        LabeledContent {
            singleLineValue(value, reserving: sample)
        } label: {
            label.fixedSize(horizontal: !wrapLabel, vertical: false)
        }
    }

    private func singleLineValue(_ value: String?, reserving sample: String, alignment: Alignment = .trailing) -> some View {
        Text(sample)
            .lineLimit(1)
            .fixedSize()
            .hidden()
            .accessibilityHidden(true)
            .overlay(alignment: alignment) {
                Text(value ?? "–").lineLimit(1).minimumScaleFactor(0.4)
            }
    }
}

private struct InspectionValueStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            configuration.label
            Spacer(minLength: 0)
            configuration.content
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

enum Metric: String, CaseIterable {
    case residents, unhoused, hungry, unemployed, technology, treasury, food, jobs, coal, goods, ore, steel, waste
    func sample(_ m: MonthlyStatistics) -> Int {
        let n = max(1, m.sampleCount)
        switch self {
        case .residents: return m.populationSum / n
        case .unhoused: return m.closingPool
        case .hungry: return m.starvingSum / n
        case .unemployed: return m.unemployedSum / n
        case .technology: return m.closingTechnology
        case .treasury: return m.closingTreasury
        case .waste: return m.marketTotals.waste / n
        default:
            guard let resource = Commodity(rawValue: rawValue) else { return 0 }
            let factor =
                resource == .steel
                ? 25 : resource == .coal ? 250 : resource == .food || resource == .jobs ? 1000 : 500
            return m.marketTotals[resource] * factor / n
        }
    }
}
