import CitySimulation

enum BuildingAtlasCatalog {
    static let categories: [BuildingKind.Group] = BuildingKind.categories.map { group in
        (group.title, group.kinds.filter { !$0.isResidence || $0 == .residenceLL }, group.symbol)
    }
    static let homes = BuildingKind.categories.flatMap(\.kinds).filter(\.isResidence)

    static func pageTitle(for kind: BuildingKind) -> String {
        kind.isResidence ? "Housing" : kind.title
    }

}

struct BuildingAtlasEntry {
    let description: String
    let consumes: String
    let produces: String
    var cargo: String? = nil
    var upkeep: String? = nil

    static func details(for kind: BuildingKind) -> Self {
        switch kind {
        case .residenceLL, .residenceML, .residenceHL, .residenceLH, .residenceMH, .residenceHH:
            Self(
                description: "Homes draw residents from the unhoused population. Food and employment support births, while goods, power, and local services affect living conditions.",
                consumes: "Food, goods, and electricity",
                produces: "Housing and workers (jobs)")
        case .farm:
            Self(
                description: "Farms feed the city and can grow a little food on their own. A full crew and electricity increase the harvest.",
                consumes: "Jobs, electricity for higher yields, and occasional waste when powered",
                produces: "Food")
        case .market:
            Self(
                description: "Markets share inventory directly with buildings within nine cells in both directions, measured from their upper-left cells. Connect a track, road, or railway to exchange stock with the transport network.",
                consumes: "Jobs to operate",
                produces: "Local distribution of food, jobs, coal, goods, ore, steel, and waste")
        case .track:
            Self(
                description: "Dirt tracks are the cheapest way to move supplies. Intersecting routes share stock through their adjoining transport cells.",
                consumes: "No maintenance supplies",
                produces: "Low-capacity freight and worker transport")
        case .road:
            Self(
                description: "Paved roads hold more stock than tracks. Roads can connect directly to tracks or railways.",
                consumes: "Goods for maintenance",
                produces: "Medium-capacity transport and maintenance waste",
                upkeep: "One transport cost unit per cell per day, charged at the annual transport rate. Uses 1 goods every 32 days when stocked.")
        case .rail:
            Self(
                description: "Railways carry the most stock and are useful for bulk freight. Keep goods and steel in the network for maintenance.",
                consumes: "Goods and steel for maintenance",
                produces: "High-capacity transport and maintenance waste",
                upkeep: "Three transport cost units per cell per day, charged at the annual transport rate. Uses 1 goods every 16 days and 1 steel every 128 days when stocked.")
        case .powerLine:
            Self(
                description: "Power lines connect grid generators and substations. A line can bridge a single intervening transport or water cell to reach the next electrical node.",
                consumes: "1 unit of electricity per cell per day",
                produces: "An electrical grid connection")
        case .substation:
            Self(
                description: "Connect the grid just north or west of the substation’s upper-left tile. It supplies nearby homes, farms, mills, and industry in a 19 × 19 area around that tile.",
                consumes: "Grid electricity",
                produces: "Local electricity distribution, including industrial power")
        case .windmill:
            Self(
                description: "Both windmill designs can power homes, farms, and mills in a 19 × 19 area around their upper-left tile. To supply industry, wire a modern windmill built at 450,000 technology or higher into the substation’s grid, even inside its coverage area. Connect just north or west of the windmill’s upper-left tile.",
                consumes: "Jobs",
                produces: "Electricity")
        case .solarPlant:
            Self(
                description: "Solar panels supply electricity when the plant has workers. Connect the plant to the grid so substations can distribute its output.",
                consumes: "Jobs",
                produces: "Grid electricity")
        case .coalPlant:
            Self(
                description: "A coal-fired station feeds large amounts of electricity to the grid and creates pollution.",
                consumes: "Coal and jobs",
                produces: "Grid electricity",
                cargo: "Receive coal.")
        case .coalMine:
            Self(
                description: "Coal mines draw from deposits around the site. Workers extract coal and load it onto transport.",
                consumes: "Jobs and underground coal reserves",
                produces: "Coal",
                cargo: "Ship coal.")
        case .oreMine:
            Self(
                description: "An open-pit mine requires at least 1,000 ore under its footprint. The exhausted pit eventually fills with water.",
                consumes: "Jobs and ore reserves beneath the mine",
                produces: "Ore",
                cargo: "Ship ore.")
        case .commune:
            Self(
                description: "This self-sufficient settlement makes small batches of raw materials and takes in waste. Communes that stay inactive long enough turn into parkland.",
                consumes: "Waste",
                produces: "Coal, ore, and steel")
        case .landfill:
            Self(
                description: "Landfills take waste from the transport network. A full landfill stops accepting waste, and the site remains unsuitable for an ore mine or a new landfill.",
                consumes: "Waste",
                produces: "Waste storage",
                cargo: "Receive waste.")
        case .port:
            Self(
                description: "A port needs river along its entire east edge. Choose which commodities to import and export in the port’s trade settings.",
                consumes: "Money for imports and local cargo for exports",
                produces: "Imported food, coal, goods, ore, or steel, plus revenue from exports",
                cargo: "Receive imports and load cargo for export.")
        case .park:
            Self(
                description: "Parkland gradually reduces pollution on its own tile. Place parks where you want green space among developed blocks.",
                consumes: "None",
                produces: "Local pollution reduction")
        case .water:
            Self(
                description: "Place water to extend waterways. A port requires river-connected water, so an isolated pond cannot serve as its river frontage.",
                consumes: "None",
                produces: "A water tile")
        case .recycling:
            Self(
                description: "The recycling centre recovers ore from waste. Supply electricity through a substation.",
                consumes: "Waste, jobs, and industrial electricity",
                produces: "Ore",
                cargo: "Receive waste and ship recovered ore.",
                upkeep: "3 per day, charged in the annual accounts.")
        case .pottery:
            Self(
                description: "Potters fire goods in two kilns. Keep them supplied with ore and coal to sustain production.",
                consumes: "Jobs, ore, and coal",
                produces: "Goods")
        case .blacksmith:
            Self(
                description: "The forge turns steel into goods. Coal heats the forge, and workers finish batches for shipment.",
                consumes: "Jobs, steel, and coal",
                produces: "Goods")
        case .mill:
            Self(
                description: "Mills process food into goods. They can run on coal or use electricity when coal is unavailable.",
                consumes: "Food, jobs, and coal or electricity",
                produces: "Goods")
        case .lightIndustry:
            Self(
                description: "Factories turn ore into goods. Steel and grid power from a substation can boost output.",
                consumes: "Jobs and ore, plus optional steel and industrial electricity",
                produces: "Goods",
                cargo: "Receive ore and optional steel, and ship goods.")
        case .heavyIndustry:
            Self(
                description: "Blast furnaces turn ore into steel. Supply grid power through a substation or bring in coal as fuel.",
                consumes: "Jobs, ore, and industrial electricity or coal",
                produces: "Steel",
                cargo: "Receive ore and coal, and ship steel.")
        case .healthCentre:
            Self(
                description: "A supplied clinic provides health coverage to housing in a 30 × 30 area. Health coverage affects living conditions and how many residents offer work.",
                consumes: "Jobs and goods",
                produces: "Health coverage for housing",
                upkeep: "2 per day before the annual adjustment. The yearly total is multiplied by 9% for each full 10,000 technology points.")
        case .fireStation:
            Self(
                description: "A supplied fire station protects buildings at risk of fire in a 36 × 36 area. Keep jobs and goods available so it can maintain coverage.",
                consumes: "Jobs and goods",
                produces: "Fire protection",
                upkeep: "1 per day before the annual adjustment. The yearly total is multiplied by 6% for each full 10,000 technology points.")
        case .cricketPitch:
            Self(
                description: "A stocked cricket pitch provides recreation to housing in a 20 × 20 area. Recreation affects how many residents offer work.",
                consumes: "Jobs and goods",
                produces: "Recreation coverage for housing",
                upkeep: "1 per day, charged in the annual accounts.")
        case .school:
            Self(
                description: "Schools improve the city’s technology when supplied with workers and goods. They also prepare students for university.",
                consumes: "Jobs and goods",
                produces: "Technology research and university intake",
                upkeep: "2 per day, charged in the annual accounts.")
        case .university:
            Self(
                description: "Universities produce research with workers and supplies. More schools per university improve intake and make research more frequent.",
                consumes: "Jobs and goods",
                produces: "Technology research",
                upkeep: "23 per day, charged in the annual accounts.")
        case .monument:
            Self(
                description: "Workers gradually build a stone monument. Once it has received 350,000 jobs, it helps advance technology until the city reaches 400,000.",
                consumes: "Jobs during construction",
                produces: "Early technology research")
        case .rocketPad:
            Self(
                description: "The pad assembles a rocket from repeated deliveries. Once it is ready, use the Launch action. Five successful test flights must precede an evacuation launch.",
                consumes: "Jobs, goods, and steel",
                produces: "Test flights and eventual evacuation flights",
                upkeep: "200 per day until launch, charged in the annual accounts.")
        }
    }
}

extension BuildingKind {
    // Compare homes at their own crowding thresholds, as in the atlas explanation.
    var atlasRates: (birth: String, death: String)? {
        switch self {
        case .residenceLL: ("Low", "Moderate")
        case .residenceML: ("High", "Moderate")
        case .residenceHL: ("Moderate", "Low")
        case .residenceLH: ("Low", "High")
        case .residenceMH: ("High", "Low")
        case .residenceHH: ("High", "High")
        default: nil
        }
    }

    var operatingNotes: [String] {
        switch self {
        case .residenceLL, .residenceML, .residenceHL, .residenceLH, .residenceMH, .residenceHH:
            [
                "The first letter gives density (low, medium or high). The second distinguishes low-tech houses from high-tech apartments and towers. Residents can move in without a road. A nearby market can supply food and goods and accept their labor. If every outlet is full of jobs, residents can become unemployed.",
                "Power, fire protection, health care and cricket make a neighborhood more attractive. Powered homes can use extra goods. Pollution drives people away. Homes that lose power after having it are particularly hard to fill."
            ]
        case .farm:
            [
                "Farmers can deliver food directly to a nearby market or load it onto passing transport. A market just outside the nine-square range gets nothing directly. Even a wooden windmill can power a farm. A farm built at higher technology gets a larger harvest when powered.",
                "Leave enough food for households before adding mills. The fields show a crop rotation, while the activity bar counts days the farm delivered food last year."
            ]
        case .market:
            [
                "A market acts as a warehouse, shop and employment office. It can pass workers from homes to a monument even when it has no food to send back. Buildings try nearby markets before adjoining transport. To move stock between markets, connect them by transport. Overlapping service areas alone won’t move freight.",
                "Select a market in Inspect to control exchange with transport. All commodities start enabled. Waste moves automatically. When waste storage is nearly full, a market trading with a track can burn waste and cause severe pollution.",
                "The stalls mostly reflect food stocks. Inspect the market to check jobs and other supplies."
            ]
        case .track:
            [
                "Tracks cause no routine pollution, but a track full of waste can burn some of it. Check waste in Transit Capacity before a small link becomes a bottleneck.",
                "A road can fill a track even when the road has plenty of room left. A market between the two balances them by percentage of capacity."
            ]
        case .road:
            [
                "Roads cost less to maintain than railways but cause more routine pollution. Keep busy routes away from homes and leave room to carry waste out.",
                "Adjoining transport shares quantities, so a narrow track connected to a road can fill first. Check each resource separately in Transit Capacity."
            ]
        case .rail:
            [
                "Use rail for long routes carrying bulk freight. It costs more than roads but produces less routine pollution.",
                "A short stretch of track can hold up a whole railway. Check the loading points and junctions for full stock before expanding production."
            ]
        case .powerLine:
            [
                "Run the wires straight across a single road, track, rail or water square. The wire must continue directly opposite. It cannot turn in the gap or span two squares.",
                "Connect just north or west of the upper-left square of a plant or substation. A bright pulse travels along lines when the grid has no deficit."
            ]
        case .substation:
            [
                "Try connecting a solar plant to a substation near housing. Inspect a home to check whether it received electricity. Green indicates an adequate grid margin, red and green a narrow margin, and red a deficit. A green light does not guarantee enough power for every batch.",
                "A second substation on the same grid extends coverage but adds no generation. Check the grid and the factory’s last batch if output falls."
            ]
        case .windmill:
            [
                "Wind power helps farms process food and lets powered households buy more goods. Wooden windmills cannot supply industry. The design and rated output are fixed when you build. An old wooden mill stays local even after you unlock modern turbines.",
                "If the blades stop, check for workers. On a modern turbine, green means an adequate grid margin, both lights mean a narrow margin and red means a deficit."
            ]
        case .solarPlant:
            [
                "Bring a wire to the north or west side of the upper-left inverter. A nearby substation needs a connection to the same grid.",
                "Newer technology raises rated output only for newly built plants. Compare the extra power with demolition and rebuilding costs before replacing an older plant."
            ]
        case .coalPlant:
            [
                "Connect wires at the upper-left corner. Leave the next square along each edge clear for coal deliveries. You can connect a road from the west and rail from the north. The plant loads from one at a time. The yard shows stored fuel, and steam can appear even while the plant lacks workers.",
                "A plant built at higher technology gets more electricity from the same coal. Consider replacing an old plant when fuel is scarce."
            ]
        case .coalMine:
            [
                "A coal survey costs 1,000,000 credits once per city. You can mine without one, but the site needs a nearby seam.",
                "Coal mining causes pollution. The piles show coal waiting to ship. Inspect the reserve to see what remains underground. Overlapping mines can work the same seam."
            ]
        case .oreMine:
            [
                "The pit widens as reserves fall. Rebuilding on the same ground won’t restore ore. Reclaiming a flooded pit means bulldozing 16 water squares.",
                "A new mine can flood the network with ore and leave recyclers unable to ship. Give recovered ore an outlet before adding a mine."
            ]
        case .commune:
            [
                "Woodcutters harvest regrowing trees for charcoal, which counts as coal. Allow several communes to supply potteries, blacksmiths and mills. They are your first local source of steel. Waste is welcome but isn’t required for production.",
                "Connect on any side or use a nearby market. The extra fire signals a steel shipment followed by other activity. The activity bar counts successful exchanges."
            ]
        case .landfill:
            [
                "You can’t recover buried waste for recycling or bulldoze the site. If waste backs up, a market can burn it and cause heavy pollution. The mound grows as it fills, then returns to grass after 200 years at capacity.",
                "Disconnect the loading points when pursuing sustainability. Even an empty delivery to an active landfill interrupts the mining and dumping goal."
            ]
        case .port:
            [
                "Select the port in Inspect. Switch on each desired import or export. All start off. A port takes half the available export stock at each connected gate. Try a track, a longer route or an intervening market to slow the flow. Large annual exports earn progressively less per credit of cargo.",
                "Any import or export interrupts the trade-free period required for sustainability."
            ]
        case .park:
            [
                "Roads, railways, coal mines and both kinds of industry produce pollution. It tends to drift northeast. Try a belt of parks between a polluter and homes downwind. Each park cleans only its own square, so leave space for more than one."
            ]
        case .water:
            [
                "The original river network includes water from the start of the game. A flooded ore pit starts as a lake unless it joins that network. Join a pond to a river along a shared edge to make it part of the river system. Cutting the connection later leaves the river designation intact.",
                "To cross with transport, bulldoze a gap and build through it. Check the demolition price first. Power lines can cross one water square without digging."
            ]
        case .recycling:
            [
                "Used goods leave waste. Building at higher technology increases the ore recovered per batch. Existing centres keep their original yield. Mills can help replace material lost in recycling by making goods from food.",
                "Keep an outlet for ore. If recovered ore backs up, processing stops even with workers, power and plenty of waste."
            ]
        case .pottery:
            [
                "The lower kiln smokes if the pottery made goods every day last month. Otherwise the upper kiln smokes while it works.",
                "Both kilns go quiet when finished goods back up or supplies run short. Check that a market or transport can take the goods. After a shortage the potters wait 20 days before trying again."
            ]
        case .blacksmith:
            [
                "Before heavy industry, allow five or six communes to supply steel for one busy forge if no one else takes their steel. Check for competing users if shipments slow.",
                "The forge animation advances after enough goods have sold. If goods pile up, make room in a market or on adjoining transport."
            ]
        case .mill:
            [
                "Food represents crops such as cotton as well as food for the table. A row of mills can starve a neighborhood. Watch for steam, then inspect activity to confirm how many days the mill produced goods. Power the farms and check food stocks as you expand.",
                "Mills try coal first. A nearby windmill can keep a mill running when coal runs short, but it won’t save coal while supplies are plentiful."
            ]
        case .lightIndustry:
            [
                "Steel doubles a batch. Grid power can quadruple it again, but the powered batch needs twice as much ore. A small batch can mean an ore shortage even with a green substation.",
                "A nearby market can supply workers, but ore, steel and finished goods need the marked connections. Look for a paved road turning toward the gate. If goods pile up, production stops. Inspect recent batches and check the freight connections for room to ship."
            ]
        case .heavyIndustry:
            [
                "The furnace tries grid power first, then coal. Without either it produces only a fifth of the normal steel, rounded down, while using the full ore input.",
                "Try rail for incoming ore and outgoing steel, a market for labor and a substation for electricity. Keep the steelworks downwind of homes to limit pollution exposure. A windmill alone cannot power the furnace. Check the last batch’s fuel and make sure there are workers to unload ore and coal."
            ]
        case .healthCentre:
            [
                "Coverage refreshes every three months. A new clinic needs time to stock up. Inspect it for the next coverage check. A shortage of jobs or goods at that check can leave homes without coverage.",
                "Check the Health layer after renewal. Health care makes homes more attractive and can reduce pollution deaths. Fewer deaths lower annual costs, and keeping people at work can increase income tax receipts."
            ]
        case .fireStation:
            [
                "Coverage refreshes every three months if enough jobs and goods are stored. A truck run signals a successful refresh. Check the Fire protection layer for gaps. Parked trucks alone don’t tell you whether a building is covered.",
                "Fire protection makes homes more attractive and helps stop fires from spreading. For sustainability, cover transport, parks and shanties too. Power lines, ore mines, monuments and rocket pads are exempt."
            ]
        case .cricketPitch:
            [
                "Coverage refreshes every three months. Keep jobs and goods on hand for the next refresh. A game on the pitch signals that coverage was renewed. Check the Cricket layer for gaps.",
                "Cricket makes homes more attractive. Place the pitch where its coverage reaches several residential blocks."
            ]
        case .school:
            [
                "A school needs far fewer goods than a university and produces less research. Check last year’s school costs in the City Report. Start with schools while your supply of goods is small, and keep them to train students once universities open.",
                "Technology erodes over time. If it starts falling, check that your schools and universities are still receiving supplies."
            ]
        case .university:
            [
                "Aim for five schools per university across the city for full intake. The ratio is updated at year-end. Fewer schools reduce the number of research days.",
                "One university fits in less space than four schools, but it needs a large, steady supply of goods. Plan for several universities to sustain very high technology. They can consume goods and jobs even on days without research. Count your schools before building another university."
            ]
        case .monument:
            [
                "Construction can soak up unemployed workers or leave nearby workshops short. Build away from busy markets and use a track to limit the flow of labor.",
                "The six stages of stonework show construction progress. Inspect the site for a progress bar. Each completed monument contributes research. It stops taking jobs and makes discoveries less often as technology rises."
            ]
        case .rocketPad:
            [
                "Each pad launches once. Five consecutive successes qualify the next flight to evacuate up to 1,000 people. A failure resets the streak and can start fires.",
                "At 800,000 technology a rocket has about an 80% chance of passing the technology check. The first few attempts also face a reliability check, even at full technology. After the ready notice you can wait and select the pad later. Assembly is complete, but the pad can still restock and upkeep continues while you wait."
            ]
        }
    }
}

extension BuildingKind {
    /// Examples of the map's visual signals, using the player's current tiles.
    var helpExamples: [(tile: String, caption: String)] {
        switch self {
        case .coalMine:
            [("coalmine-empty", "Empty yard"), ("coalmine-low", "Low stock"),
             ("coalmine-med", "Medium stock"), ("coalmine-full", "High stock")]
        case .oreMine:
            [("oremine1", "New pit"), ("oremine3", "Expanding"), ("oremine5", "Deep pit"),
             ("oremine8", "Nearly spent")]
        case .landfill:
            [("tip0", "New site"), ("tip2", "Quarter full"), ("tip4", "Half full"),
             ("tip6", "Three quarters"), ("tip8", "Full")]
        case .monument:
            [("monument0", "Site"), ("monument1", "First stones"), ("monument2", "40%"),
             ("monument3", "60%"), ("monument4", "80%"), ("monument5", "Complete")]
        case .pottery:
            [("pottery0", "No supplies"), ("pottery1", "Clear kilns"),
             ("pottery4", "Upper kiln"), ("pottery8", "Lower kiln")]
        case .windmill:
            [("windmill1w", "Local only"), ("windmill1r", "Deficit"),
             ("windmill1rg", "Narrow margin"), ("windmill1g", "Adequate")]
        case .rocketPad:
            [("rocket1", "Foundation"), ("rocket3", "Integration"), ("rocket6", "Ready"),
             ("rocketflown", "Launched")]
        case .mill:
            [("mill0", "Idle"), ("mill4", "Steam")]
        case .blacksmith:
            [("blacksmith0", "Idle"), ("blacksmith4", "Hot forge")]
        default: []
        }
    }
}
