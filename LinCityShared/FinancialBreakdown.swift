import CitySimulation

/// The same annual categories back the dashboards and City Report.
struct FinancialBreakdown {
    typealias Row = (label: String, amount: Int?)
    let year: AnnualReport?

    var operatingTotal: Int? { year.map { $0.operating.total + $0.interest } }

    var income: [Row] {
        [
            ("Income tax", year?.income),
            ("Coal tax", year?.coal),
            ("Goods tax", year?.goods),
            ("Export tax", year?.exports),
        ]
    }

    var expenses: [Row] {
        [
            ("Operating costs incl. interest", operatingTotal),
            ("Unemployment", year?.unemployment),
            ("Transport", year?.transport),
            ("Imports", year?.imports),
        ]
    }

    var operatingCosts: [Row] {
        let costs = year?.operating
        return [
            ("Interest", year?.interest),
            ("Schools", costs?.schools),
            ("Universities", costs?.universities),
            ("Unnatural deaths", costs?.deaths),
            ("Windmills", costs?.windmills),
            ("Health centres", costs?.health),
            ("Rocket pads", costs?.rocketPads),
            ("Fire stations", costs?.fire),
            ("Cricket", costs?.cricket),
            ("Recycling", costs?.recycling),
        ]
    }
}
