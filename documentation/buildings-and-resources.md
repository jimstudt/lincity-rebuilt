# Construction and resource requirements

Use the [simulation calendar](simulation.md) for all periods. Group names below cover player construction choices. Fire, burnt ground, shanties, bare ground and continuation cells are simulation states. Source references use the [1.12.0 tree](../resources/lincity-1.12.0/).

## B1 · Availability and price

Side is the width and height in map cells. Multiply the unlock column by 1,000 to get raw technology. An available tool stays available until technology falls **below** (unlock − integer unlock / 10) × 1,000. High-tech housing (LH, MH, HH) requires at least 300,000 technology whenever it is placed. Reevaluate availability as technology changes and after a new game or load. The build price is the integer part of base + base × (multiplier × technology) / 1,000,000. The C calculation uses single precision. Demolition uses a flat fee. Fire is the percentage chance **when targeted**, before coverage protection.

| Group | Side | Unlock | Base | Multiplier | Demolish | Fire % |
|---|---:|---:|---:|---:|---:|---:|
| Power line | 1 | 200 | 100 | 2 | 100 | 0 |
| Solar plant | 4 | 500 | 500000 | 5 | 100000 | 33 |
| Substation | 2 | 200 | 500 | 2 | 100 | 50 |
| Residence LL | 3 | 0 | 1000 | 25 | 1000 | 75 |
| Farm | 4 | 0 | 1000 | 20 | 100 | 20 |
| Market | 2 | 0 | 100 | 25 | 100 | 80 |
| Track | 1 | 0 | 1 | 25 | 10 | 4 |
| Coalmine | 4 | 85 | 10000 | 25 | 10000 | 85 |
| Railway | 1 | 180 | 500 | 10 | 1000 | 6 |
| Coal plant | 4 | 200 | 100000 | 5 | 200000 | 80 |
| Road | 1 | 50 | 100 | 25 | 50 | 4 |
| Light industry | 3 | 160 | 20000 | 25 | 20000 | 70 |
| University | 3 | 150 | 20000 | 25 | 20000 | 40 |
| Commune | 4 | 0 | 1 | 2 | 1000 | 30 |
| Ore mine | 4 | 0 | 500 | 10 | 500000 | 0 |
| Rubbish tip | 4 | 0 | 10000 | 25 | 1000000 | 50 |
| Port | 4 | 35 | 100000 | 2 | 1000 | 50 |
| Heavy industry | 4 | 170 | 50000 | 20 | 70000 | 80 |
| Park | 1 | 2 | 1000 | 25 | 1000 | 1 |
| Recycle | 2 | 232 | 100000 | 5 | 1000 | 10 |
| Water | 1 | 0 | 1000000 | 2 | 1000000 | 0 |
| Health centre | 2 | 110 | 100000 | 2 | 1000 | 2 |
| Rocket pad | 4 | 750 | 700000 | 2 | 1 | 0 |
| Windmill | 2 | 30 | 20000 | 25 | 1000 | 10 |
| Monument | 2 | 0 | 10000 | 25 | 1000000 | 0 |
| School | 2 | 1 | 10000 | 25 | 10000 | 40 |
| Blacksmith | 2 | 3 | 5000 | 25 | 1000 | 60 |
| Mill | 2 | 25 | 10000 | 25 | 1000 | 60 |
| Pottery | 2 | 0 | 1000 | 25 | 1000 | 50 |
| Fire station | 2 | 22 | 20000 | 10 | 1000 | 0 |
| Cricket pitch | 2 | 12 | 2000 | 3 | 1000 | 20 |
| Residence ML | 3 | 0 | 2000 | 25 | 1000 | 75 |
| Residence HL | 3 | 0 | 4000 | 25 | 1000 | 75 |
| Residence LH | 3 | 300 | 800 | 25 | 1000 | 75 |
| Residence MH | 3 | 300 | 1600 | 25 | 1000 | 75 |
| Residence HH | 3 | 300 | 3200 | 25 | 1000 | 75 |

Evidence — `lintypes.c` table `main_groups` and function `get_group_cost`, `lin-city.h` group constants, `module_buttons.c` function `update_avail_modules`, `engine.c` function `do_random_fire`. High-tech residence availability comes from `mouse.c` function `choose_residence`. The HH row uses HH prices and type mapping despite a repeated LH identifier in group entry 40. A tip's listed fee is inaccessible through normal demolition.

## B2 · Placement and removal

- Check the entire square for available land within the [98×98 buildable interior](world-and-persistence.md). Apply the same boundary to every transport segment. Use its upper-left origin. Occupied secondary cells refer back to that origin. Reject invalid placement without charging, registering or partially placing it. A negative starting balance blocks solar plants, universities, parks, recycling and rocket pads. Zero allows a purchase that creates debt.
- Permit up to 512 markets and a separate shared limit of 512 substations and windmills. A newly built market starts with 2,000 jobs and transport exchange enabled for all six configurable resources. A port requires river flags at all four cells immediately east of its footprint. Placing water recomputes river connectivity.
- Derive the cells for preview, placement, extraction and removal from each building’s declared footprint. Ore mines and rubbish tips (landfills) each occupy 4×4. Reject either building if any of the 16 cells has the former-landfill flag.
- An ore mine requires at least 1,000 ore reserve units summed across the full footprint. Previously mined land remains eligible if it meets the usual placement rules and this minimum. A landfill may use depleted mine land without a minimum reserve.
- On successful landfill placement, set the permanent `wasLandfill` flag on every footprint cell. Preserve each cell’s actual ore reserve. Canceled or rejected placements leave all flags and reserves intact. This replaces the original 3×3 checks and doubled-reserve marker in `engine.c` function `place_item`.
- On success record build technology where applicable, initialize group state, update connections and power grids, and charge once. Track, road and rail routes can reuse identical segments free. Replacing another transport type requires overwrite mode and incurs removal and construction charges. For a partially blocked route, stop at the first obstruction and wait for explicit confirmation. Apply the confirmed section and its charges together, exactly once. Preview and cancellation leave the map, connections and treasury intact. See [route planning U2](map-and-interface.md).
- Resolve demolition from any occupied cell. Return occupants to the pool, unregister facilities, update counts and clear the footprint. Retain reserves, pollution and landfill history. Bare land costs nothing. Warn before removing monuments, water and shanties. A shanty ignites and costs 100,000. Active fire can be reduced to burnt land for 1,000 before its burn counter reaches the limit. Reject manual tip removal. Removing a mine leaves water on cells with less than 500 ore reserve.

Evidence — `mouse.c` placement checks, `mt_perm`, `check_bulldoze_area`, `engine.c` functions `no_credit_build`, `place_item`, `bulldoze_item`, `do_bulldoze_area`, `shrtypes.c` function `set_mappoint`, `market.c` function `add_a_market`, `power.c` function `add_a_substation`.

## B3 · Distribution and trade

Treat jobs as labor supplied by residences. Keep inventories local. A nearby market and transport around a building offer distinct supply paths. The following capacity constants govern storage and exchange calculations. Apply the specific checks in each transfer function.

| Resource | Track | Road | Rail | Market |
|---|---:|---:|---:|---:|
| Food | 2,048 | 8,192 | 32,768 | 262,144 |
| Jobs | 1,024 | 5,120 | 25,600 | 76,800 |
| Coal | 64 | 512 | 4,096 | 8,192 |
| Goods | 2,048 | 10,240 | 51,200 | 204,800 |
| Ore | 4,096 | 16,384 | 65,536 | 131,072 |
| Steel | 128 | 512 | 2,048 | 4,096 |
| Waste | 1,024 | 5,120 | 25,600 | 76,800 |

- For food, jobs and goods, scan markets in current order. Both absolute origin offsets must be below ten. Food and goods require stock strictly greater than the request. Jobs require more than integer 3 × request / 2. Deduct the request once. Jobs increase the income tax base. Goods increase goods usage and tax base and generate integer quantity / 3 waste.
- When markets cannot satisfy a request, examine adjacent transport around the footprint, excluding corners. The size-specific routines rotate their starting point and can combine stock. A failed withdrawal leaves stock intact. Use the corresponding deposit rules for output. Some producers access only designated transport positions.
- Track, road and rail redistribute each resource among the current cell and connected cardinal neighbors. Equalize raw quantities up to each tile's capacity and give rounding remainders to the active tile first, within its available space. Road and rail add one and three daily transport cost units respectively. Keep periodic pollution and waste burning at capacity. Convert goods and rail steel into waste only when the tile has room for it. See [D26](decisions.md#d26--enforce-transport-tile-capacities).
- Markets balance each enabled resource with each adjacent track, road or rail cell in turn. For capacities M (market) and T (transport), compute r = floor(1,000 × M / (M + T)). The target market stock is floor(combined stock × r / 1,000). Adjust it as needed so the remaining stock fits in the transport tile and the market stays within its capacity or drains a pre-existing surplus. Waste always participates.
- Each market has one **Exchange with transport** toggle for each of jobs, food, coal, ore, goods and steel. Turning one off stops both directions for that resource at that market. Nearby buildings can still deposit and withdraw directly. Ports have independent **Import** and **Export** settings for each traded commodity, both off by default. See `CHANGES` lines 272–292, `help/market2.hlp`, `help/port.hlp` and [decision D06](decisions.md).
- Ports trade food, coal, ore, goods and steel through the transport cells immediately west and north of the origin. Track each direction and commodity monthly. Each day with positive exports adds one technology point, as does positive importing. Both interrupt the port streak. Carry export remainders modulo 100 into the next day's tax calculation.

Evidence — `lin-city.h` capacity constants, `market.c` resource getters and setters, `get_stuff2/3/4`, `do_market`, `deal_with_transport`, `transport.c` function `general_transport` and mode updates, `mouse.c` function `do_market_cb_template`, `help/market2.hlp`, `engine.c` function `do_port` and buy/sell routines.

## B4 · Electricity

Map connected grids separately. Lines may step across one transport or water cell. Older windmills below 450,000 construction technology serve locally. Supply from staffed windmills and solar plants, and from coal plants with stored fuel and labor, accrues for the next step.

**Coal loading.** Below 100,000 stored coal, check the transport west of the plant at offset (−1, 1), then north at (1, −1). Use the first connection with coal. Loading requires 18 jobs. If the crew is unavailable, leave both coal stocks unchanged and add no loading pollution. Otherwise transfer half the transport's coal, rounded up, to the plant and add one pollution at the plant. Generation from stored inputs remains independent of loading. See [D20](decisions.md#d20--require-a-crew-on-both-coal-plant-loading-connections).

At day start subtract one unit per line from available power. Compare remaining supply with prior demand. Negative margin means deficit, margin below integer gross supply / 4 means marginal, otherwise adequate. Reset generation, demand and local delivery counters. For a request, try registered providers within nine cells on both axes. Skip windmills when the caller blocks them. Use the first eligible provider whose grid can cover the whole request. If no grid can do so, count each reachable grid once and split the request in proportion to its remaining power. Round to whole units by largest remainder, breaking ties in provider order. Deduct and record delivered power only when the whole request can be filled. Count demand once, recording a failed request in the same proportions or on the first eligible grid if all are empty. See [D30](decisions.md#d30--share-large-power-requests-across-reachable-grids).

Evidence — `power.c` functions `map_power_grid`, `check_grid`, `power_time_step`, `get_power`, `do_windmill`, `do_power_source`, `do_power_source_coal`, `power.h` grid predicates.

### Daily power overlay demand

The power overlay consumes electricity in addition to ordinary building loads. Sample its active state once per simulation day after grid settlement and before building requests. If either the main map or the overview uses the power layer, apply one daily charge. Showing both counts once. Toggling between steps, pausing and redrawing consume no electricity. Frame rate, viewport size, zoom, screen resolution and simulation speed cannot change the charge for a given day.

**Proposed starting rate for playtesting.** Request one unit per grid per active day, including independent windmill grids. Record one unit of demand on each grid and deduct it only where supply is available. A shortage stays local to that grid. Each grid pays its own overlay charge.

The original help explicitly describes a cost. Both drawing paths request one unit per painted cell. The Swift rule moves the cost into the simulation so rendering frequency cannot affect demand. See `help/msb-power.hlp`, `screen.c` functions `draw_mini_screen_power` and `update_main_screen_power`, and `power.c` function `get_power`.

## B5 · Production and services

Retain stock, activity and progress per building. Use the named routines in `engine.c` and the matching constants in `lin-city.h` for batch sizes, storage limits, shortage branches and costs. A building with stored inputs may continue after its supply route is cut.

| System | Behavior to preserve | Source function |
|---|---|---|
| Residences | Six classes consume food and power, supply jobs and purchase goods. See [S3](simulation.md). | `do_residence` |
| Farms | First request one job. If unavailable offer 30 food. With 13 more jobs offer 137 unpowered or 550 plus the construction-tech bonus powered. Unpowered farms with one or four total jobs offer 47 or 64 food, respectively. The four-job harvest includes the 30-food baseline (D29). Return the extra jobs if delivery fails. | `do_organic_farm` |
| Construction technology | Store the level at construction for farms, solar, wind, coal plants and recycling. Farm bonus is integer 550 × build level / 1,000,000. Generator capacity scales from base to twice base at 100%. | `place_item`, `update_tech_dep` |
| Mines | Use labor to extract finite reserves and load transport. Coal searches nearby deposits. One successful ore dig consumes one reserve unit for 5,000 ore. Exhaustion can convert the mine to water. | `do_coalmine`, `do_oremine` |
| Communes | Offer two coal and six ore, seek 20 waste, offer two steel every tenth day and track prolonged inactivity. | `do_commune` |
| Workshops | Pottery uses ore, coal and jobs. A blacksmith uses steel, coal and jobs. A mill uses food, labor and coal or electricity. Each produces goods. | `do_pottery`, `do_blacksmith`, `do_mill` |
| Industrial plants | Light industry makes goods from ore and labor with steel and power bonuses. Heavy industry produces steel with ore, labor and power or coal. Preserve transport loading, reduced production and pollution. | `do_industry_l`, `do_industry_h` |
| Waste | Recycling uses labor and electricity to recover ore from waste. Tips take groups of ten waste from west and north, store one unit per group, and age for 200 years once full. Landfill history survives clearance. | `do_recycle`, `do_tip` |
| Education | A supplied school adds two technology points per productive update. Universities follow [S4](simulation.md). Monuments require accumulated labor and provide diminishing early research after completion. | `do_school`, `do_university`, `do_monument` |
| Services | Stock jobs and goods. On coverage day consume 300 days of both or provide no coverage. Fire, health and cricket ranges are 18, 15 and 10. For each axis include origin minus range and exclude origin plus range, clipped to the world. | `do_fire_cover`, `do_health_cover`, `do_cricket_cover` |
| Environment and evacuation | Parks mitigate pollution. Rocket pads accumulate jobs, goods and steel through construction stages. Present the launch choice when ready. See [S6–S7](simulation.md). | `do_parkland`, `do_rocket_pad`, `launch_rocket` |

See [acceptance scenarios](acceptance-scenarios.md) for boundary and shortage checks.
