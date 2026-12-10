import CitySimulation

/// Both entry points use the same reading order and destinations.
enum HelpPage: Hashable {
    case topic(HelpTopic)
    case building(BuildingKind)

    struct Section {
        let title: String
        let pages: [HelpPage]

        init(_ title: String, _ topics: [HelpTopic]) {
            self.title = title
            pages = topics.map(HelpPage.topic)
        }

        init(buildings group: BuildingKind.Group) {
            title = "Buildings · " + group.title
            pages = group.kinds.map(HelpPage.building)
        }
    }

    static let sections: [Section] = [
        Section("Introduction", [.welcome, .village, .construction, .inspection, .keyboard]),
        Section("City life", [.population, .services, .fire, .pollution, .economy, .finance, .technology]),
        Section("Networks", [.transport, .localTrade, .marketTrade, .freight, .crossings, .power, .wires, .survey]),
        Section("Materials and labor", [.food, .jobs, .coal, .ore, .steel, .goods, .waste]),
        Section("City goals", [.sustainability, .evacuation]),
        Section("About LinCity Rebuilt", [.aboutRebuild, .deviations, .credits, .licensing])
    ] + BuildingAtlasCatalog.categories.map { Section(buildings: $0) }

    static let order = sections.flatMap(\.pages)

    var title: String {
        switch self {
        case .topic(let topic): topic.rawValue
        case .building(let kind): BuildingAtlasCatalog.pageTitle(for: kind)
        }
    }

    var identifier: String {
        switch self {
        case .topic(let topic): String(describing: topic)
        case .building(let kind): kind.rawValue
        }
    }

    func neighbor(_ offset: Int) -> HelpPage? {
        guard let index = Self.order.firstIndex(of: self), Self.order.indices.contains(index + offset) else {
            return nil
        }
        return Self.order[index + offset]
    }
}

enum HelpTopic: String, CaseIterable {
    case welcome = "Welcome to LinCity Rebuilt"
    case village = "Your first village"
    case construction = "Building and bulldozing"
    case inspection = "Reading the map"
    case keyboard = "Keyboard shortcuts"
    case population = "Population and housing"
    case services = "Service coverage"
    case fire = "Fire and recovery"
    case pollution = "Pollution"
    case economy = "The city economy"
    case finance = "Taxes and expenses"
    case technology = "Technology"
    case transport = "Transport"
    case localTrade = "Trading nearby"
    case marketTrade = "Market controls"
    case freight = "Loading freight"
    case crossings = "Crossing rivers"
    case power = "Electricity"
    case wires = "Connecting power lines"
    case survey = "Finding coal"
    case food = "Food"
    case jobs = "Jobs"
    case coal = "Coal"
    case ore = "Ore"
    case steel = "Steel"
    case goods = "Goods"
    case waste = "Waste"
    case sustainability = "A sustainable city"
    case evacuation = "Leaving by rocket"
    case aboutRebuild = "About the Rebuild"
    case deviations = "Deviations from The Original"
    case credits = "Credits"
    case licensing = "Licensing"

    struct Article {
        let introduction: String
        let sections: [(heading: String, text: String)]

        init(_ introduction: String, _ sections: (String, String)...) {
            self.introduction = introduction
            self.sections = sections
        }
    }

    var article: Article {
        switch self {
        case .welcome:
            Article("LinCity Rebuilt brings the classic LinCity to Mac and iPad. Start by feeding a few households. By the time you have a city, you’ll be deciding how to keep it running after the mines run dry.",
                ("Play with the original artwork", Self.classicTileInstructions),
                ("Start small", "Choose a village to see a working layout, or start on bare land. Pause while you plan. You can still inspect sites, build and bulldoze. Follow Next for a first settlement, or open Buildings to look up a particular site."),
                ("Choose a future", "Build a sustainable city with renewable power and recycled materials, or launch rockets to evacuate everyone. You can keep developing your city without pursuing either goal."),
                ("Keep a turning point", "LinCity Rebuilt resumes your open city automatically. Make a named save before a big experiment. When opening a different save, you can keep changes to your current save, discard them or cancel."))
        case .village:
            Article("Start with a market, a farm and a few low-tech homes. Keep the upper-left square of each building within nine squares of the market’s upper-left square on both axes.",
                ("Close the food loop", "Homes send workers to the market. The farm draws workers and sends back food. Resume play and inspect the market. If food keeps falling, add another farm before you build more homes."),
                ("Make your first goods", "Put communes and a pottery in range. The communes supply charcoal and ore. The pottery needs both, plus workers and somewhere to send its goods. You can do all of this without a road."),
                ("Grow carefully", "Use a monument to employ spare workers and develop technology. Add a school when you can spare goods. Connect distant districts with tracks and check that waste has somewhere to go."))
        case .construction:
            Article("Pause to lay out a district. A cyan outline means the site is available. A red outline means something blocks construction.",
                ("Place a building", Self.placement),
                ("Draw a route", "Drag a track, road or railway across the map. Check the route and cost before confirming a preview. Parks and power lines follow a single straight row or column."),
                ("Clear a site", "Choose Bulldoze and select a square. Drag a line or rectangle to remove matching sites. Area removal always asks first, as does a single removal over 1,000 credits. Check the atlas before placing an expensive monument or digging water. Landfills cannot be bulldozed."))
        case .inspection:
            Article("Select Inspect and hold on a square to read its details. Release to close the panel. You can do this while paused.",
                ("Choose a layer", "On iPad, press Layers and slide to a layer. Release to select it. Close the key with the X to keep the overlay visible. Select the same layer again to see its key, or choose Terrain to clear the overlay."),
                ("Read the stock", "Inventory shows stock alongside capacity. A full output store can stop a workshop just as surely as an empty input store. Check the activity bar for the last completed period. Farms report a year, most other sites a month."),
                ("Check the neighborhood", "Hold on a market or service building to see its reach. Red highlights identify potential customers. Use the coverage layers to check which squares actually receive a service."),
                ("Follow a shortage", "Choose Transit Capacity and a resource. Gray is empty, green is below three quarters, amber is nearly full and red is full. Trace the route back from the building that is waiting."))
        case .keyboard:
            Article("Use these keys on Mac or with a hardware keyboard on iPad. Use the map shortcuts while playing. On Mac, click the map to return keyboard focus to it after using the building search.",
                ("Move around", "Use the arrow keys to pan. To fit the whole city on-screen, press Home on Mac or 0 on iPad."),
                ("Tools and playback", "I selects Inspect. B selects Bulldoze. Space pauses or resumes the city."),
                ("Map overlays", Self.overlayShortcuts),
                ("Mac menus", "View → Overlay lists the layer keys. ⌘+ and ⌘− zoom, ⌘0 fits the city, and ⌘M toggles the mini-map. ⌘N opens New City, ⌘O opens Saved Cities, and ⌘S saves the city."))
        case .population:
            Article("Residents move between homes and the unhoused population. They need no passenger route to move in. A growing city can have empty homes and unhoused people at the same time.",
                ("Find room", "Use Housing Occupancy to locate green homes with room, amber homes at their crowding threshold and red overcrowded homes. Inspect a home for food, employment, power and services. An attractive home fills more readily."),
                ("Balance growth", "Births and natural deaths are checked per home. Many small homes can produce more births than a few large ones with the same total population. Compare the housing types when planning a district."),
                ("Shanty towns", "As technology advances, a large unhoused population can lead to shanties near markets. They draw supplies and add pollution. Bulldozing one starts a fire. Relieve the housing shortage and provide fire protection."))
        case .services:
            Article("Health centres and cricket pitches benefit homes. Fire stations protect a much wider range of sites. All three need workers and goods.",
                ("Plan for the next check", "Every three months the city renews coverage. Each facility must have enough of both supplies at that moment. Hold on it to see the next check and whether it is ready. Missing a check can leave a gap until the next one."),
                ("Verify coverage", "Use Health, Cricket or Fire protection to see covered squares in green and unserved squares in red. A building’s upper-left square determines whether it receives the service. A market in range can supply the facility without a road."))
        case .fire:
            Article("When a fire starts, City news pauses play. Choose Show on Map to go there, or OK to stay where you are. The event log keeps the location. The red flame at the top stays lit while a fire is active.",
                ("Prevent spread", "Fire coverage can prevent ordinary fires from starting or spreading into protected sites. A rocket crash or the demolition of a shanty can start fires even under cover."),
                ("After a fire", "A burning building is lost. People displaced from homes join the unhoused population. Burned ground gradually recovers. Check supplies and transport around the gap before rebuilding."))
        case .pollution:
            Article("Pollution stays on the land and drifts between squares. Waste travels as cargo. Burning waste turns one problem into the other.",
                ("Build downwind", "Pollution drifts more often north and east than south and west. Put factories, coal mines and coal plants northeast of homes where possible. Leave room for a strip of parks between them."),
                ("Look for hot spots", "Roads, rail, workshops and shanties also pollute. Watch for waste burning at overloaded links and markets. In Pollution, green means below 4, amber means 4 to 599 and red means 600 or more."),
                ("Protect residents", "Pollution makes homes less attractive and can kill residents. Health care reduces the danger. Parks gradually clean their own squares. Communes can take waste but do not clean the air like parks."))
        case .economy:
            Article("Use the City Report to compare today’s city with its recent history. A single busy day can hide a shortage that has been building for months.",
                ("Watch the city live", "Open Resources or People in the Mac sidebar or the iPad Panels menu. On iPad, drag a panel by its title. Resources adds up stocks in markets, including waste. Green bars point right for gains since last month’s end. Red bars point left for losses. The first comparison appears after a month closes."),
                ("Read the trends", "The top figures are current. Charts end at the last completed month. Treasury, technology and unhoused counts are month-end readings. Other trends are averages. Stock charts estimate supplies in markets, excluding cargo still in transit."),
                ("Diagnose a decline", "Rising unemployment alongside falling food can mean workers and farms cannot reach one another. Check both ends of the route. Look at the Starvation and Unemployment layers to find the affected homes."),
                ("Check the accounts", "After the first year, compare last year’s revenue and expenses. Construction comes straight out of the treasury, so a profitable city can still run short of cash during expansion."))
        case .finance:
            Article("The city settles its accounts annually. Building and bulldozing change the treasury immediately. The City Report separates last year’s revenue from the cost of keeping the city running.",
                ("Revenue", "Using workers generates income tax. Mining coal and using goods also bring in taxes. Ports earn export revenue, with discounts on large annual totals."),
                ("Expenses", "Allow for unemployment, transport maintenance, imports, interest and operating costs. Schools, universities, services, recycling and unlaunched rockets draw on the budget. Health and fire costs rise with technology."),
                ("When money runs short", "Debt can incur interest. A negative balance blocks new parks, universities, recycling centres, solar plants and rocket pads. Check both the construction price and upkeep before expanding."))
        case .technology:
            Article("Technology unlocks new buildings and improves some new installations. A million points corresponds to 100% on the original technology scale.",
                ("Develop research", "Start with monuments, then supply schools and universities. Schools train students for universities. Imports and exports can also add technology."),
                ("Keep up with losses", "At low levels the city makes a little progress on its own. Above 11,000, technology erodes each month. A larger population and higher technology increase the loss. Losing a university or its supply of goods can reverse years of growth."),
                ("Compare old and new", "Inspect farms, generators and recycling centres to see what their construction technology bought. They keep those capabilities when technology changes. Building prices also change as your city advances."))
        case .transport:
            Article("Track, road and rail can carry food, jobs, coal, goods, ore, steel and waste at the same time. Each resource has its own capacity. A full load of ore still leaves room for food.",
                ("Local deliveries", "People can walk to a market and farms can deliver there directly. Start with a market near homes and workplaces. Use transport to bring in distant supplies or serve buildings beyond its reach."),
                ("Changing capacity", "Touching routes share quantities up to each square’s limit. A track holds 1,024 waste and a road holds 5,120. The track can be full while the road has room."),
                ("Join through a market", "End the track and road on separate sides of a market. Keep the routes from touching each other. The market balances each connection by percentage of capacity, leaving more cargo on the larger route."))
        case .localTrade:
            Article("Local trade uses the upper-left squares of the market and building. Count up to nine squares horizontally and nine vertically. A building eight across and eight down is within reach. A building ten squares due east is outside.",
                ("Who can trade?", "Homes offer labor and collect food and goods. Farms deliver food. Potteries, blacksmiths and mills can get their materials and sell their goods through a nearby market. Schools, services and construction sites can get supplies this way too."),
                ("Where supplies come from", "For ordinary deliveries, a building tries a nearby market with enough stock or space, then adjoining transport. Markets generally hold more than a single route square. A market can supply workers to a steelworks, but the steelworks still needs freight connections for ore and steel."))
        case .marketTrade:
            Article("In Inspect, select a market briefly to open Trade settings. Each switch allows exchange with adjoining transport in both directions. All switches start on.",
                ("Keep a supply local", "Turn off ore to keep ore on the passing route out of this market. Nearby communes can still send ore directly to the market and local potteries can draw it."),
                ("Move goods farther", "Markets need a transport link to exchange freight with one another. Waste always travels across that link. A port has separate import and export controls and starts with both off."))
        case .freight:
            Article("The atlas marks freight connections in gold. Track, road and rail all work at these points. Transport passing another part of the building may supply labor without moving cargo.",
                ("Find the gate", "For mines, industry, recycling centres, ports and landfills, connect immediately north or west of the upper-left square. Either works. A coal plant has its electrical connection there, so move the coal delivery one square farther along the edge."),
                ("Try a coal route", "Run a road from the west gate of a mine to the north loading point of a coal plant. A railway can collect coal from the mine’s north gate as well. Check that a road between the buildings actually touches the right square at both ends."))
        case .crossings:
            Article("Transport needs clear ground. To cross a river, bulldoze a strip of water and lay track, road or rail in the gap. The result works like a bridge.",
                ("Pick a narrow stretch", "Every water square is expensive to clear. The remaining river on either side keeps its river status. Leave the whole east side of an existing port intact."),
                ("Cross with a wire", "If you need only electricity on the other bank, look for a one-square crossing. Power lines can span it without disturbing the water."))
        case .power:
            Article("Homes, farms and mills can draw directly from windmills or substations. Light industry, heavy industry and recycling need a substation to use electricity.",
                ("Supply a district", "Wire a generator into the substation’s grid. Consumers within nine squares on both axes can draw from it without individual wires. A modern windmill can feed the grid only if connected, even when it stands next to the factory."),
                ("Read the Power layer", "Green means access through a substation, amber means local wind power only and red means unavailable. The layer itself uses one unit of power per grid each active day."),
                ("Check a large request", "An available grid can still lack enough power for a batch. A light factory requests 2,250 units without steel or 4,500 with steel. If no single grid can supply the batch, it can draw proportionally from several grids through reachable substations. It still needs the full amount to run."))
        case .wires:
            Article("Run wires to the upper-left square of a solar plant, coal plant, modern windmill or substation. Approach from the north or west. Wooden windmills serve only nearby consumers.",
                ("One gap, straight across", "A wire can reach a grid connection across one intervening track, road, railway or water square. Put the two ends directly opposite one another. An offset end, a bend inside the gap or two intervening squares breaks the connection."),
                ("Test the circuit", "Try a solar plant connected by a line to a substation near housing. Inspect the substation for grid status and the home for electricity. A nearby consumer does not need a wire to its door."))
        case .survey:
            Article("Coal is concentrated in underground seams. Choose Survey Coal in the Mac sidebar or the iPad city menu to unlock the Coal layer. It costs 1,000,000 credits once per city. You can decline and try a mine by trial and error.",
                ("Choose a site", "Gray means no coal, amber marks a smaller deposit and green marks at least 5,000. A mine searches a 16 × 16 area around its upper-left square. Nearby mines can exhaust the same deposits."),
                ("Read the yard", "An empty yard can mean prompt shipping or exhausted reserves. Inspect the mine for reserves and stored coal. If the piles grow, check the workers and the freight connection."))
        case .food:
            Article("Farms produce food and ports can import it. Households need food every day. Hunger encourages people to move away and can cause deaths.",
                ("Watch the mills", "Food also includes crops such as cotton and wool. Mills turn them into goods. A new row of mills can empty a market that used to feed the whole district."),
                ("Find the hungry homes", "The Starvation layer shows how recently homes went hungry. Red means within 20 days, amber means 20 to 99 days and green means no recent hunger. Check nearby farms for workers and power."))
        case .jobs:
            Article("Jobs are units of labor. Residents supply them and workplaces take them. A market full of jobs has workers looking for an employer.",
                ("Follow the workers", "A home can send labor to a market that supplies a nearby monument. Unless a farm or a transport connection also supplies food, those workers can still go hungry."),
                ("Find a mismatch", "If local markets cannot accept labor and no adjoining route can take it, unemployment can rise. Connect a surplus district to a short one. Check the Unemployment layer for persistent trouble."),
                ("Keep people working", "The number of workers depends on population and recent employment. Health and cricket coverage help employed homes supply more labor. A monument needs workers during construction only."))
        case .coal:
            Article("Coal fires power stations, pottery kilns and blacksmiths’ forges. Mills try coal before electricity. Steelworks try electricity before coal.",
                ("Start with charcoal", "Communes coppice woods to make charcoal, which counts as coal. Several can support early workshops. A large power station usually needs a much larger supply."),
                ("Plan for depletion", "Mines use finite reserves. Survey before committing to a mine, or import coal through a port. Coal from a commune does not count as mining."))
        case .ore:
            Article("Potteries make goods from ore. Light industry also makes goods from it, and heavy industry smelts it into steel.",
                ("Choose a source", "Communes supply small quantities. Mines produce large loads until their ground is exhausted. Recycling centres recover ore from waste. Ports can import it."),
                ("Protect recycling", "If fresh ore fills every route, recyclers can run out of room to ship. Check ore and waste separately. Limit the mine’s access to the district or give the recycler a dedicated outlet."))
        case .steel:
            Article("Blacksmiths turn steel into goods. Light industry uses it to increase output. Railways need it for upkeep and rocket pads consume large quantities during construction.",
                ("Before the steelworks", "Commune shipments are small and intermittent. Allow several communes per busy forge, or import steel when ports become available."),
                ("Scale up", "Feed ore to heavy industry and provide grid electricity or coal. Leave room to ship the finished steel. Light industry can keep working without steel at a lower rate."))
        case .goods:
            Article("Potteries, blacksmiths, mills and light industry all make goods. Ports can import them. Supplied homes are more attractive, and using goods generates tax revenue.",
                ("Leave room for services", "Schools, universities, clinics, fire stations and cricket pitches all draw goods. A shortage can interrupt research or cause an entire district to lose coverage."),
                ("Plan the return trip", "Using goods creates waste where the supply came from. Check the market and the route out of the district before expanding production."))
        case .waste:
            Article("Waste is cargo. When a building takes goods from a market, waste goes back to that market. When it takes goods from transport, it tries to put waste on the surrounding transport.",
                ("Find a destination", "Communes can take waste directly from markets. Powered farms occasionally take some too. Connect a recycling centre or landfill at a gold loading point for larger loads. Buried waste cannot be retrieved."),
                ("Catch a backup", "Choose waste in Transit Capacity. A full transport square can burn waste, so a falling inventory alongside rising pollution can mean burning. Near capacity, a market exchanging with a track can cause an especially large pollution spike."))
        case .sustainability:
            Article("The City Report tracks six goals. All six must be satisfied together. A setback resets the affected streak, so watch the shortest progress bars before making a large change.",
                ("180 years each", "Avoid mining and dumping, and separately avoid imports and exports. Disconnect active landfills even if you think the route is empty. Replace mined resources with communes, recycling and renewable power."),
                ("60 years each", "Keep the treasury level or rising at each annual check. Keep average housed population plus the unhoused at 5,000 or more and within 2.5% of the baseline. Missing the target sets a new baseline."),
                ("120 years of technology", "Keep technology at or above 500,000 and within 1% of the highest level in the current streak. A failed check starts a new comparison."),
                ("60 years of fire coverage", "Every three years, cover every building except power lines, ore mines, monuments and rocket pads. Include parks, transport, fire stations, shanties and actively burning squares. Water and empty land need no coverage."))
        case .evacuation:
            Article("You can finish by taking everyone off the planet. Build a new rocket pad for each flight. Accumulate five consecutive successful test flights before carrying passengers.",
                ("Choose when to fly", "Select a ready pad in Inspect to review launch. Early flights can fail even with advanced technology. A failure can start fires and resets the streak. You can keep several rockets ready, but each still costs money."),
                ("Shrink the city", "Each successful passenger flight takes up to 1,000 people. Keep enough workers and supplies for the remaining pads. Scale back other industries as the workforce shrinks."))
        case .aboutRebuild:
            Article("I spent many hours playing LinCity. Eventually I no longer had any hardware that could run it. I thought other people might enjoy it too, so I rewrote it from the ground up in Swift for modern Macs and iPads.\n\n— Jim Studt",
                ("Why there’s no iPhone version", "All that panning and scrolling on a phone would annoy me so much I’d never get through testing it."),
                ("New artwork", "I couldn’t meet the original artwork’s GPL-2 distribution terms through the App Store, so the app ships with new tiles. The originals are available as a separate Classic download."),
                ("Keeping the look", "The old map tiles made clever use of a palette of about 170 colors. Their high-contrast dithering can be a shock on modern displays. I kept the new tiles recognizable and softened the colors and textures. If you miss the old look, go ahead and knock your retinas out. \(Self.classicTileInstructions)"),
                ("What changed in play", "While analyzing and documenting the original game, I found bugs that affected gameplay. In most cases I changed the behavior to make it less surprising. If you know the original well, you’ll notice some differences."),
                ("After release", "For a short while after the initial release, I may read feedback and consider an update. After that, I expect to revisit it only to bump the version and reupload it to the App Store from time to time to keep it available. The source is MIT licensed, so you’re free to use, change, and share it under that license."))
        case .deviations:
            Article("LinCity Rebuilt uses LinCity 1.12.0 as its baseline. Here are the changes you may notice, along with a few original rules the rebuild makes clearer.",
                ("Map and controls", "The map pans and zooms in a resizable Mac window or across the iPad screen. Mac has collapsible sidebars and iPad has touch controls and movable panels. Both apps share one simulation and have a building picker with tile previews."),
                ("Pause and decisions", "Pause stops the simulation and gameplay timers. You can still inspect, build and bulldoze. Trade settings, blocking dialogs and route previews also suspend play and respect your earlier pause setting when they close."),
                ("Simulation speed", "The three presets keep the original nominal pace of 60, 20 or 1 real seconds per city year. The clock keeps fractions of a step, so rounding cannot turn the fastest preset into unlimited speed."),
                ("Map boundary", "The world still measures 100 by 100 cells, with a 98 by 98 buildable interior. Construction checks the outer boundary even when you zoom out far enough to see it."),
                ("Starting villages", "If 90 attempts fail to find a place for a starter village, the game generates fresh terrain and tries again. The original could keep searching the same unsuitable map."),
                ("Ore mines and landfills", "Placement checks all 16 cells of both sites. An ore mine still needs at least 1,000 ore across its site. A landfill marks its full footprint permanently and preserves the actual ore there."),
                ("Blocked transport routes", "If an obstacle blocks a track, road or rail drag, the preview shows the section you can build and its cost. Confirm it before spending anything, or adjust or cancel the route."),
                ("Power lines and parks", "Drag to place a straight row or column of power lines or parks. Matching tiles count toward the line at no extra cost. If something blocks the line, confirm the preview to build up to the obstruction."),
                ("Bulldozing", "A single site costing more than 1,000 credits to remove shows the fee and asks for confirmation. Area demolition always asks."),
                ("Sharing power across grids", "A building first asks for all its power from one reachable grid. If it needs several grids, each contributes the same fraction of its available supply. This lets early windmills together power a full HL residence, whose demand can grow beyond what one wooden windmill can supply."),
                ("Electricity monitoring", "Viewing the power layer requests one unit of electricity per grid per active city day. Zooming, redrawing or opening the minimap cannot increase that day’s charge."),
                ("Markets and ports", "Markets have one transport exchange switch each for food, jobs, coal, ore, goods and steel. A switch allows stock to move in either direction. Waste exchange is automatic and nearby buildings can still trade directly. Ports keep separate Import and Export switches."),
                ("Coal deliveries to power plants", "Both loading approaches require a crew. If workers are unavailable, the north-side approach now leaves coal on the transport tile and avoids generating pollution from a delivery that never happened."),
                ("Transport capacity", "Neighboring tracks, roads and rail still balance raw quantities. Each tile now stops accepting a resource at its capacity. Market exchanges still balance by relative capacity and can draw down old surpluses. Road and rail wear can only turn goods and steel into waste if the waste fits. Excess cargo in older Rebuilt saves waits on its transport tile until there is room."),
                ("Starvation history", "A home that has never gone hungry starts out healthy on the Starvation layer. An actual starvation event on the first day still counts."),
                ("Map artwork and animation", "New tiles ship with the game. Classic tiles are available as an optional download. Stock and activity determine the image you see, and timed artwork follows active play. Farm seasons and power-line pulses vary by location without changing the simulation."),
                ("Commune campfires", "The steel-production campfire appears if the commune ships steel at the day-40 check and moves coal, ore or waste at the day-48 check. Handling other cargo on day 40 no longer disqualifies a commune that shipped steel."),
                ("Unpowered farm yields", "An unpowered farm with four jobs now produces 64 food per day. LinCity 1.12.0 gave that crew only 34 food, less than the 47 produced with one job. Adding the 30-food baseline to the four-job harvest makes output rise with staffing."),
                ("Farm seasons", "Active farms advance to their next image every 300 city days, cycling through sowing, shoots, ripening and harvest. The original held a single image for each year of the four-year rotation. Farm output is still food."),
                ("Pottery kilns", "When supplies run out, the artwork shows empty bays until a successful retry. While working, the lower kiln smokes after a completed month with 100 productive days. The upper kiln signals a lighter month. Supply and output blockages take precedence."),
                ("Save format", "Rebuilt resumes your current city automatically and keeps named saves as separate restore points. Its save format is incompatible with original LinCity saves and scenarios."),
                ("Exact continuation", "Saves retain the random sequence, timers and in-progress state, including the year’s university intake. With the same game rules, commands and active play time, a saved city evolves the same way when reopened on either platform."),
                ("Local saves and iCloud", "The game saves locally first, then syncs through your private iCloud account when available. If two devices change the same save independently, both versions are kept so you can choose which to continue or keep both cities."),
                ("Rocket evacuation", "Passenger flights stop boarding at 1,000 people. Each flight starts at a randomly chosen occupied home, giving homes across the map a turn to board first. The result shows the actual number evacuated, including on the final flight."),
                ("Sustainability tolerances", "The rebuild follows the original simulation’s thresholds where the old documentation differs. Population can vary by up to 2.5% and technology can fall by up to 1% from its tracked high, subject to the original minimums."))
        case .credits:
            Article("LinCity Rebuilt is Jim Studt’s reimplementation of classic LinCity for modern players on Mac and iPad.",
                ("Original LinCity authors", "Ian (I. J.) Peters started LinCity in 1995 (© 1995–1997). Greg Sharp resumed development and maintained the game (© 1997–2003). Corey Keasling contributed X11 map navigation and drag-to-build tools and became co-maintainer (© 2000–2003)."),
                ("Testing, artwork and ideas", "Mike, Fly, and Jasper contributed testing, icons, and ideas. Rab tested and broke things. Warwick Allison contributed the solar power station icon and reported a bug."),
                ("Ports and build support", "David Allan Finch ported LinCity to Solaris 2.5, John Woodgate to HP-UX, Victor Langeveld to FreeBSD, Frederic Roussel to IRIX, Ronald Van Iwaarden to OS/2, and Simon Baldwin to SCO. Alexander Mai contributed OS/2 fixes. Kamal Hathi and Kevin Routley helped with MSVC 6 builds, Jeffrey Drake with Borland C++Builder, and Andreas Eibach with Cygwin."),
                ("Fixes and improvements", "Thomas M. Ott suggested optimizations, found bugs, and rewrote functions. Kay Hamacher helped track down tile corruption. Erik Schoenfelder wrote the man page and fixed a bug. Chris J. Kiick and Jason Short contributed fixes. Alexander Klink and Papadimitriou Spiros helped resolve loading bugs. Holger Dietze contributed a transport fix, Timothy C. Hagman found a mouse-input bug, and Brian Grossman contributed X11 pointer confinement."),
                ("Graphics, simulation and translation", "Gilbert Baumann contributed X11 grayscale support and a graphics performance fix. Joern Rennecke fixed overflow and division-by-zero bugs. Scot Wilcoxon overhauled the tile type data. Dàvik added gettext support and translated the game into Catalan."),
                ("Thanks", "These names come from the LinCity 1.12.0 copyright notice and Acknowledgements. Thanks also to the many players who tested the game, reported bugs, and suggested improvements."))
        case .licensing:
            Article("LinCity Rebuilt is available under the MIT License.",
                ("LinCity Rebuilt source", "Jim Studt wrote LinCity Rebuilt from a specification based on the original LinCity. The GitHub repository contains the Swift source and its MIT license."),
                ("Original LinCity 1.12.0", "Version 1.12.0 was the baseline for the rebuild’s specification and game rules. The original LinCity is licensed under the GNU General Public License, version 2 (GPL-2). The original source archive includes its copyright and license notices."))
        }
    }

    private static var overlayShortcuts: String {
        let layers = Layer.allCases.map { layer in
            let key = layer == .normal ? "Period (.)" : String(layer.keyboardKey.character).uppercased()
            return "\(key) · \(layer.rawValue)"
        }
        return layers.joined(separator: "\n") + "\nSurvey coal before selecting the Coal overlay."
    }

    private static var classicTileInstructions: String {
        #if os(iOS)
        "Open Tile Set in the ellipsis menu and choose Classic to download the original LinCity 1.12.0 tiles. Once downloaded, they work offline."
        #else
        "Open Tile Set in the City menu and choose Classic to download the original LinCity 1.12.0 tiles. Once downloaded, they work offline."
        #endif
    }

    private static var placement: String {
        #if os(iOS)
        "Drag a building from the list for one placement. The outline floats above your finger. Select a tool to use it repeatedly. In Inspect, drag to pan and pinch to zoom."
        #else
        "Drag from the sidebar to build once or click a tool to place repeatedly. Hold Option and drag from an existing building or tile to place another of the same type. Drag or scroll to pan, pinch to zoom and press Space to pause. Press I for Inspect, B for Bulldoze or Escape to cancel."
        #endif
    }
}

// Related reading follows the original help links, with extra routes for newer topics.
extension HelpPage {
    var related: [HelpPage] {
        switch self {
        case .topic(.welcome):
            [.topic(.village), .topic(.inspection), .topic(.keyboard), .topic(.sustainability), .topic(.evacuation),
             .building(.residenceLL), .topic(.aboutRebuild), .topic(.deviations), .topic(.credits), .topic(.licensing)]
        case .topic(.aboutRebuild):
            [.topic(.deviations), .topic(.credits), .topic(.licensing)]
        case .topic(.deviations):
            [.topic(.aboutRebuild), .topic(.construction), .topic(.transport), .topic(.sustainability)]
        case .topic(.credits):
            [.topic(.licensing), .topic(.aboutRebuild), .topic(.welcome)]
        case .topic(.licensing):
            [.topic(.credits)]
        case .topic(.village):
            [.building(.residenceLL), .building(.pottery), .building(.farm), .building(.market),
             .building(.commune), .building(.oreMine), .building(.track), .topic(.jobs), .topic(.food),
             .topic(.goods), .building(.monument), .building(.school)]
        case .topic(.construction):
            [.topic(.transport), .building(.water), .building(.monument), .building(.landfill)]
        case .topic(.inspection):
            [.topic(.keyboard), .topic(.services), .topic(.transport), .building(.market), .topic(.pollution)]
        case .topic(.keyboard):
            [.topic(.inspection), .topic(.construction)]
        case .topic(.population):
            [.building(.residenceLL), .topic(.jobs), .topic(.food), .topic(.pollution), .topic(.services)]
        case .topic(.services):
            [.building(.healthCentre), .building(.fireStation), .building(.cricketPitch), .building(.market),
             .topic(.goods), .topic(.jobs)]
        case .topic(.fire):
            [.building(.fireStation), .topic(.services), .topic(.pollution), .building(.rocketPad)]
        case .topic(.pollution):
            [.building(.park), .topic(.waste), .building(.healthCentre), .building(.lightIndustry),
             .building(.heavyIndustry), .building(.coalPlant)]
        case .topic(.economy):
            [.topic(.finance), .topic(.population), .topic(.food), .topic(.jobs), .topic(.goods),
             .topic(.sustainability)]
        case .topic(.finance):
            [.topic(.economy), .topic(.goods), .topic(.coal), .building(.port), .building(.university)]
        case .topic(.technology):
            [.building(.school), .building(.university), .building(.monument), .building(.solarPlant),
             .building(.recycling), .building(.windmill)]
        case .topic(.transport):
            [.building(.residenceLL), .building(.market), .topic(.localTrade), .building(.track),
             .building(.road), .building(.rail)]
        case .topic(.localTrade):
            [.building(.residenceLL), .building(.solarPlant), .building(.farm), .building(.university),
             .building(.healthCentre), .building(.rocketPad), .building(.windmill), .building(.monument),
             .building(.school), .building(.blacksmith), .building(.mill), .building(.pottery),
             .topic(.freight), .topic(.jobs), .building(.market)]
        case .topic(.marketTrade):
            [.topic(.transport), .building(.market), .building(.port), .topic(.waste)]
        case .topic(.freight):
            [.building(.lightIndustry), .building(.oreMine), .building(.landfill), .building(.port),
             .building(.coalMine), .building(.heavyIndustry), .building(.recycling), .building(.coalPlant),
             .building(.market), .topic(.crossings), .topic(.transport)]
        case .topic(.crossings):
            [.building(.water), .building(.powerLine)]
        case .topic(.power):
            [.building(.windmill), .building(.substation), .building(.solarPlant), .building(.coalPlant),
             .building(.powerLine), .building(.lightIndustry), .building(.heavyIndustry), .building(.recycling)]
        case .topic(.wires):
            [.building(.powerLine), .building(.water), .topic(.crossings)]
        case .topic(.survey):
            [.topic(.coal), .topic(.transport), .building(.coalMine), .building(.coalPlant)]
        case .topic(.food):
            [.building(.farm), .building(.mill), .building(.port), .building(.residenceLL)]
        case .topic(.jobs):
            [.building(.residenceLL), .topic(.transport), .building(.market), .building(.healthCentre),
             .building(.monument)]
        case .topic(.coal):
            [.building(.coalMine), .building(.commune), .building(.pottery), .building(.blacksmith),
             .building(.mill), .building(.coalPlant), .building(.heavyIndustry), .building(.port)]
        case .topic(.ore):
            [.building(.commune), .building(.oreMine), .building(.recycling), .building(.pottery),
             .building(.lightIndustry), .building(.heavyIndustry)]
        case .topic(.steel):
            [.building(.commune), .building(.heavyIndustry), .building(.blacksmith), .building(.lightIndustry),
             .building(.rail), .building(.rocketPad)]
        case .topic(.goods):
            [.building(.pottery), .building(.blacksmith), .building(.mill), .building(.lightIndustry),
             .topic(.waste), .topic(.finance)]
        case .topic(.waste):
            [.building(.market), .building(.landfill), .building(.recycling), .building(.commune),
             .topic(.pollution)]
        case .topic(.sustainability):
            [.building(.fireStation), .building(.recycling), .topic(.finance), .topic(.technology),
             .topic(.evacuation)]
        case .topic(.evacuation):
            [.building(.rocketPad), .topic(.steel), .topic(.goods), .topic(.technology), .topic(.fire)]
        case .building(.residenceLL), .building(.residenceML), .building(.residenceHL),
             .building(.residenceLH), .building(.residenceMH), .building(.residenceHH):
            [.building(.market), .topic(.population), .topic(.jobs), .topic(.food), .topic(.goods),
             .topic(.services), .topic(.pollution)]
        case .building(.farm):
            [.building(.market), .topic(.technology), .topic(.transport), .building(.windmill),
             .topic(.food), .topic(.localTrade)]
        case .building(.market):
            [.building(.monument), .building(.residenceLL), .topic(.marketTrade), .topic(.food),
             .topic(.jobs), .topic(.coal), .topic(.goods), .topic(.ore), .topic(.steel), .topic(.transport)]
        case .building(.track):
            [.topic(.transport), .building(.commune), .building(.road), .building(.rail), .topic(.waste)]
        case .building(.road):
            [.topic(.transport), .building(.commune), .topic(.pollution), .building(.track), .building(.rail),
             .topic(.waste)]
        case .building(.rail):
            [.topic(.transport), .building(.commune), .topic(.pollution), .building(.track), .building(.road),
             .topic(.steel)]
        case .building(.powerLine):
            [.building(.substation), .building(.solarPlant), .topic(.wires), .topic(.power), .building(.coalPlant),
             .building(.windmill)]
        case .building(.substation):
            [.building(.powerLine), .building(.solarPlant), .building(.residenceLL), .topic(.power),
             .building(.windmill), .building(.lightIndustry), .building(.heavyIndustry)]
        case .building(.windmill):
            [.topic(.power), .building(.powerLine), .building(.farm), .building(.mill), .building(.residenceLL),
             .topic(.technology)]
        case .building(.solarPlant):
            [.building(.substation), .building(.powerLine), .building(.residenceLL), .topic(.technology),
             .topic(.power), .topic(.jobs)]
        case .building(.coalPlant):
            [.topic(.transport), .topic(.technology), .building(.powerLine), .topic(.coal), .building(.substation),
             .topic(.pollution)]
        case .building(.coalMine):
            [.building(.coalPlant), .topic(.survey), .topic(.coal), .topic(.jobs), .topic(.pollution)]
        case .building(.oreMine):
            [.topic(.ore), .topic(.freight), .building(.water)]
        case .building(.commune):
            [.building(.pottery), .building(.blacksmith), .building(.mill), .building(.oreMine),
             .topic(.steel), .topic(.coal), .topic(.waste), .building(.market)]
        case .building(.landfill):
            [.building(.market), .topic(.waste), .topic(.freight), .topic(.sustainability)]
        case .building(.port):
            [.building(.water), .topic(.transport), .building(.market), .topic(.coal), .topic(.ore),
             .topic(.goods), .topic(.steel), .topic(.food), .topic(.marketTrade), .topic(.finance)]
        case .building(.park):
            [.topic(.pollution), .building(.residenceLL)]
        case .building(.water):
            [.building(.port), .topic(.crossings), .topic(.wires)]
        case .building(.recycling):
            [.topic(.waste), .topic(.ore), .topic(.power), .topic(.technology), .topic(.sustainability)]
        case .building(.pottery):
            [.topic(.transport), .topic(.ore), .topic(.coal), .topic(.jobs), .building(.market),
             .topic(.goods)]
        case .building(.blacksmith):
            [.building(.market), .topic(.ore), .building(.commune), .topic(.steel), .topic(.goods),
             .topic(.coal), .topic(.jobs)]
        case .building(.mill):
            [.topic(.goods), .topic(.food), .topic(.coal), .topic(.jobs), .topic(.transport), .building(.windmill),
             .building(.market), .building(.farm)]
        case .building(.lightIndustry):
            [.topic(.transport), .building(.road), .building(.rail), .building(.market), .topic(.ore),
             .topic(.steel), .topic(.goods), .topic(.power)]
        case .building(.heavyIndustry):
            [.topic(.pollution), .building(.substation), .building(.market), .topic(.transport),
             .topic(.power), .topic(.coal), .topic(.ore), .topic(.steel), .topic(.jobs)]
        case .building(.healthCentre):
            [.topic(.services), .topic(.inspection), .building(.residenceLL), .topic(.jobs), .topic(.goods),
             .building(.market), .topic(.pollution)]
        case .building(.fireStation):
            [.topic(.inspection), .topic(.goods), .building(.market), .topic(.jobs), .topic(.fire),
             .topic(.services), .topic(.sustainability)]
        case .building(.cricketPitch):
            [.topic(.inspection), .topic(.goods), .building(.market), .topic(.jobs), .topic(.services),
             .building(.residenceLL)]
        case .building(.school):
            [.building(.market), .building(.university), .topic(.transport), .topic(.goods), .topic(.jobs),
             .topic(.technology)]
        case .building(.university):
            [.building(.market), .topic(.transport), .topic(.goods), .topic(.jobs), .building(.school),
             .topic(.technology)]
        case .building(.monument):
            [.building(.market), .topic(.technology), .topic(.jobs), .topic(.construction)]
        case .building(.rocketPad):
            [.topic(.evacuation), .building(.market), .topic(.steel), .topic(.goods), .topic(.jobs)]
        }
    }
}
