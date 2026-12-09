import CitySimulation

extension BuildingKind {
    typealias Group = (title: String, kinds: [BuildingKind], symbol: String)
    static let essentials: Group = ("Essentials", [.farm, .market, .track, .commune, .pottery], "square.grid.2x2.fill")
    static let groups = [essentials] + categories
    static let categories: [Group] = [
        (
            "Housing", [.residenceLL, .residenceML, .residenceHL, .residenceLH, .residenceMH, .residenceHH, .commune],
            "house.fill"
        ),
        ("Transport", [.track, .road, .rail, .port], "road.lanes"),
        ("Resources", [.farm, .oreMine, .coalMine, .landfill, .recycling, .water, .park], "leaf.fill"),
        ("Industry", [.pottery, .blacksmith, .mill, .lightIndustry, .heavyIndustry], "gearshape.2.fill"),
        ("Power", [.windmill, .powerLine, .substation, .coalPlant, .solarPlant], "bolt.fill"),
        (
            "Community",
            [.market, .monument, .school, .university, .healthCentre, .fireStation, .cricketPitch, .rocketPad],
            "person.3.fill"
        ),
    ]

    var title: String { details.0 }
    var tile: String { details.1 }

    func constructionTile(at technology: Int) -> String {
        self == .windmill && technology < Self.modernWindmillTechnology ? "windmill1w" : tile
    }

    var hint: String { details.2 }

    private var details: (String, String, String) {
        switch self {
        case .farm: ("Farm", "farm3", "Workers grow food. Supply power for higher yields.")
        case .market:
            (
                "Market", "market-med",
                "Distributes goods, jobs and food nearby. Connect transport along its edges."
            )
        case .residenceLL:
            ("Residence LL", "reslowlow", "Crowding above 50 residents. Homes use food and supply workers.")
        case .residenceML:
            ("Residence ML", "resmedlow", "Crowding above 100 residents. Homes use food and supply workers.")
        case .residenceHL:
            ("Residence HL", "reshilow", "Crowding above 200 residents. Homes use food and supply workers.")
        case .residenceLH:
            ("Residence LH", "reslowhi", "Crowding above 100 residents. Homes use food and supply workers.")
        case .residenceMH:
            ("Residence MH", "resmedhi", "Crowding above 200 residents. Homes use food and supply workers.")
        case .residenceHH:
            ("Residence HH", "reshihi", "Crowding above 400 residents. Homes use food and supply workers.")
        case .track: ("Track", "tracklr", "Drag a route to move supplies between buildings.")
        case .road: ("Road", "roadlr", "Higher capacity than track. Uses goods for upkeep.")
        case .rail: ("Rail", "raillr", "High capacity. Requires goods and steel for upkeep.")
        case .powerLine:
            (
                "Power line", "powerlhl",
                "Connects generators to substations. Each line costs one power unit daily."
            )
        case .solarPlant: ("Solar plant", "powerssolar", "Produces grid power with workers and sunlight.")
        case .substation:
            ("Substation", "substation-G", "Distributes grid electricity to homes and industry.")
        case .windmill:
            ("Windmill", "windmill1g", "Workers generate local power. Advanced turbines connect to the grid.")
        case .coalPlant:
            (
                "Coal plant", "powerscoal-med",
                "Supply coal from the north or west and provide jobs to generate power."
            )
        case .coalMine:
            ("Coal mine", "coalmine-med", "Workers extract nearby coal. Provide transport for output.")
        case .oreMine:
            ("Ore mine", "oremine2", "Needs at least 1,000 ore under its footprint and adjoining transport.")
        case .commune: ("Commune", "commune", "Produces coal, ore and steel for adjacent transport.")
        case .landfill:
            ("Landfill", "tip3", "Takes waste from transport. Cannot be demolished or mined afterward.")
        case .port:
            (
                "Port", "ex_port",
                "Needs four river cells along its east edge. Configure imports and exports separately."
            )
        case .lightIndustry:
            ("Light industry", "industryll1", "Uses workers and raw materials to produce goods.")
        case .heavyIndustry:
            ("Heavy industry", "industryhm1", "Smelts ore into steel. Supply workers and power or coal.")
        case .park: ("Park", "parkland-plane", "Reduces local pollution.")
        case .water: ("Water", "water", "Extends waterways. Expensive to remove.")
        case .recycling: ("Recycling", "recycle-centre", "Uses labor and power to recover ore from waste.")
        case .healthCentre: ("Health centre", "health", "Supply jobs and goods for local health coverage.")
        case .fireStation:
            ("Fire station", "firestation", "Supply jobs and goods to protect the area against fires.")
        case .cricketPitch: ("Cricket pitch", "cricket1", "Supply jobs and goods for recreation coverage.")
        case .school: ("School", "school0", "Uses jobs and goods to develop technology.")
        case .university:
            ("University", "university", "Research requires jobs, goods and an educated population.")
        case .rocketPad:
            ("Rocket pad", "rocket1", "Accumulate jobs, goods and steel, then launch from the inspector.")
        case .monument:
            ("Monument", "monument5", "Requires 350,000 jobs to complete. Produces early research.")
        case .blacksmith: ("Blacksmith", "blacksmith1", "Turns steel, coal and labor into goods.")
        case .mill: ("Mill", "mill1", "Uses food, jobs and energy to produce goods.")
        case .pottery: ("Pottery", "pottery1", "Uses jobs, coal and ore to produce goods.")
        }
    }
}

extension ConstructionError {
    var reason: String {
        switch self {
        case .outsideInterior: "Keep the entire footprint inside the border."
        case .locked: "More technology required."
        case .occupied(let p): "Occupied at \(p.x), \(p.y)."
        case .creditRequired: "Clear your debt before building this."
        case .marketLimit: "The city already has 512 markets."
        case .providerLimit: "The city already has 512 power providers."
        case .missingRiver: "A port needs river along all four eastern cells."
        case .formerLandfill: "A former landfill blocks this site."
        case .insufficientOre: "The site needs at least 1,000 ore."
        case .protectedLandfill: "An active landfill cannot be removed."
        case .confirmationRequired: "Confirm removal first."
        case .fireAlreadyEnded: "This fire has already burned out."
        case .invalidRoute: "Use a continuous route."
        case .previewChanged: "The quote changed. Review it and confirm again."
        }
    }
}
