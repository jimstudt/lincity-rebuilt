# LinCity Rebuilt decision log

The baseline is [LinCity 1.12.0](../resources/lincity-1.12.0/). Each accepted decision records what changes and why. The linked requirements define the behavior, and the case numbers refer to [acceptance scenarios](acceptance-scenarios.md). Keep the decision IDs stable as the project evolves.

## Accepted decisions

### D01 · Scalable map and native controls

The original ties the viewport to fixed-size tiles and mouse controls. Support pan, zoom and overlays across resizable Mac windows and iPad displays, with controls suited to pointer and touch. This lets the player see more of the city without changing the simulation's map dimensions. The Mac implementation uses Metal for both map views and SwiftUI for the surrounding controls.

[Map and interface U1–U4](map-and-interface.md) · A31–A35 · Reference `geometry.c`, `mouse.c`, `screen.c`.

### D02 · Native saves with cross-device synchronization

Use a versioned Swift save model and synchronize saved cities between the player's Macs and iPads. Original game saves and scenario files are excluded from reading and writing. This lets a player continue a city across devices while the model evolves independently of the historical file layout. D18 defines the local save, iCloud and conflict policies.

[World and persistence W3–W5](world-and-persistence.md) · [Saved cities U6](map-and-interface.md) · A28–A30, A37–A42 · Reference `ldsvguts.c`.

### D03 · Charge for power monitoring once per active day

The original help warns that monitoring consumes electricity. Drawing either power view requests electricity per painted cell. Preserve the cost as a daily simulation event when the layer is active, counted once across both views. This keeps demand independent of display size, frame rate and zoom. One unit per grid per active day is a proposed tuning value.

[Power B4](buildings-and-resources.md) · [Overlays U4](map-and-interface.md) · A33, A43–A45 · Reference `help/msb-power.hlp`, `screen.c`, `power.c`.

### D04 · True pause

The original loop permits extra steps during some paused actions. Freeze steps and gameplay timers until the player resumes. Apply construction and demolition immediately and keep inspection available. This gives the player time to plan and edit without advancing the city or accumulating catch-up time.

[Clock S1 and fire S6](simulation.md) · [Time controls U5](map-and-interface.md) · A36, A46–A48 · Reference `main.c` around `let_one_through`, `engine.c` function `do_fire`.

### D05 · Full ore mine and landfill footprints

The original checks nine cells for placement and marks landfill by doubling ore. Use the entire declared footprint for both buildings, currently 16 cells. Retain the 1,000-unit minimum for ore mines. Mark every landfill cell permanently with `wasLandfill` and preserve its actual ore. This closes the bottom and right edge loopholes and prevents landfill history from creating mineable ore.

[Placement B2](buildings-and-resources.md) · [World W1 and saves W3](world-and-persistence.md) · A17, A49–A51 · Reference `engine.c` functions `place_item`, `do_oremine` and `bulldoze_item`.

### D06 · Market exchange and port controls

The 0.96 release notes describe proportional balancing and explicitly combine market buying and selling. In 1.12.0 the shared market and port dialog still shows two checkboxes. Market transport code uses only the Buy flag. The visible Sell checkbox changes a stored bit with no effect on market transfers. Ports use both directions independently.

| Original market Buy | Original market Sell | Exchange with adjacent transport |
|---|---|---|
| On | Either | Balance stocks in either direction according to relative capacity. |
| Off | Either | Block transfers of that resource in both directions. |

Show one “Exchange with transport” switch for each of jobs, food, coal, ore, goods and steel, enabled by default. Leave waste automatic and nearby buildings free to trade directly. Keep separate Import and Export controls at ports. This matches the simulation while removing an ineffective control. Independent one-way market transfers would introduce a new routing rule.

[Distribution B3](buildings-and-resources.md) · [Inspector U3](map-and-interface.md) · [Saved state W3](world-and-persistence.md) · A52–A56 · Reference `CHANGES` lines 272–292, `help/market2.hlp`, `screen.c` function `draw_cb_template`, `mouse.c` function `do_market_cb_template`, `market.c` function `deal_with_transport`, `engine.c` function `do_port`.

### D07 · Evacuation capacity and starting residence

The original checks remaining seats only between full passes over the map. It can exceed the documented 1,000-person capacity. Stop boarding as soon as the flight fills. Choose a starting residence uniformly from occupied homes once per evacuation flight so a partial pass does not systematically favor the upper-left corner. Keep the original order of one person per home per pass, followed by the unhoused pool. Report actual passengers and recognize both partial and full final flights.

[Evacuation S7](simulation.md) · [Launch results U3](map-and-interface.md) · A11, A57–A60 · Reference `engine.c` functions `launch_rocket` and `remove_people`, `help/rocket.hlp`, `messages/launch-evac.mes`.

### D08 · Deterministic simulation and exact save restoration

The original seeds its generator from wall time and omits its current state from saves. Native saves preserve the complete generator state, update order, gameplay timers and in-progress simulation data. For the same rules version, ordered player commands and elapsed gameplay time, a restored city must evolve exactly as it would have without interruption, including across Mac and iPad. This makes a saved city reproducible for both players and regression tests.

This includes the current year's university intake. The original loader recalculates it from current buildings, which can change the next research award after a midyear edit. Native restoration keeps the rate until the annual update. Workshop cycles that cause pollution also retain their remaining gameplay time independently of drawing.

[Simulation S2 and S4](simulation.md) · [Saved state W3](world-and-persistence.md) · A07, A29, A61–A63 · Reference `main.c` call to `srand`, `engine.c` function `shuffle_mappoint_array`, `ldsvguts.c` functions `save_city_raw` and `load_city`.

### D09 · World size and construction boundary

Preserve the 100×100 simulation world and its 98×98 buildable interior. Reserve the outermost row and column on each side for simulation calculations. The original viewport enforced this margin. The Swift game applies it to construction independently of the camera so zooming out cannot expose extra building sites.

[World W1](world-and-persistence.md) · [Placement B2](buildings-and-resources.md) · A64–A65 · Reference `lin-city.h` constant `WORLD_SIDE_LEN` and `geometry.c` function `adjust_main_origin`.

### D10 · Bounded random village placement

The original village search can loop indefinitely on unsuitable terrain. Limit candidate sites per map, then generate fresh terrain if all attempts fail. Continue the deterministic random sequence across retries and clear discarded world state. The proposed initial limit of 90 candidates follows the original watchdog value.

[New games W2](world-and-persistence.md) · [Determinism S2](simulation.md) · A66–A67 · Reference `simulate.c` functions `random_start` and `new_city`.

### D11 · Sustainability thresholds

Preserve the original calculation where the help and comments disagree. Population may vary by ±2.5% from its baseline. Technology may fall by up to 1% from its tracked high. Both boundaries qualify, subject to the existing minimums of 5,000 people and 500,000 technology units. This keeps original cities’ sustainability targets consistent with the simulation.

[Sustainability S7](simulation.md) · A09, A68–A69 · Reference `simulate.c` function `sustainability_test` and `help/sustain.hlp`.

### D12 · Optional starvation history

The original overlay interprets an initial zero timestamp as a starvation event on day zero. Store the last starvation day as an optional value per residence. Show a home with no event as healthy immediately. Preserve actual dates, including zero, across saves so the existing recovery bands apply accurately.

[Population S3](simulation.md) · [Overlays U4](map-and-interface.md) · [Saved state W3](world-and-persistence.md) · A05, A35, A70–A71 · Reference `engine.c` function `do_residence` and `screen.c` function `draw_mini_screen_starve`.

### D13 · Temporary pauses during player decisions

Freeze steps and gameplay timers during blocking dialogs, market and port configuration, and route planning. Keep time stopped through nested dialogs and pending route confirmations. When the final activity ends, restore the prior speed while respecting a manual pause. This keeps the city stable while the player reviews a decision.

[Clock S1](simulation.md) · [Time controls U5](map-and-interface.md) · A72–A74 · Reference `main.c` checks around `do_time_step`.

### D14 · Confirm partially blocked transport routes

Preview the continuous portion of a track, road or rail route up to the first blocked cell. Show the obstruction and the cost of what can be built. Require explicit confirmation on Mac and iPad so a drag ending at an obstacle cannot spend money unexpectedly. Allow adjustment or cancellation before committing.

[Placement B2](buildings-and-resources.md) · [Route preview U1–U2](map-and-interface.md) · A32, A74–A76 · Reference `mouse.c` functions `mt_draw` and `mt_perm`.

### D15 · Preserve nominal simulation speeds

Keep the original nominal year durations of 60 seconds on Slow, 20 on Medium and 1 on Fast. The player controls use fixed 1×, 3× and 60× presets. The simulation clock still supports development and test overrides. Preserve fractional timing so the original integer delay calculation cannot turn Fast into unlimited speed.

[Simulation clock S1](simulation.md) · [Speed controls U5](map-and-interface.md) · A36, A77–A78 · Reference `lin-city.h` speed constants and `main.c` calculation of `next_time_step`.

### D16 · Map, sidebars and bottom-center pane

Fill the window with the map. Make each side independently collapsible and keep the speed controls and event log together in a separate bottom-center pane. Use building icons in the native picker so players can recognize construction choices quickly. The proposed Mac sidebar assignments follow the original visual grouping.

[Map and interface](map-and-interface.md) · A79–A81 · [Original screenshots](https://lincity.sourceforge.net/screenshots/index.html)

### D17 · Mac first and a dedicated iPad experience

Develop macOS first. Expect most play on iPad and optimize its interaction design for sustained touch use. Use native controls on each platform. Share simulation behavior and saved cities while allowing distinct layouts, gestures and workflows.

The iPad app supports all four orientations on iPad mini. Float round Inspect, Bulldoze and construction category buttons on the left. Expand a category into an icon list and collapse it on selection, drag-out or outside touch. Keep the map stationary throughout. Use a Liquid Glass status capsule and right-edge buttons that reveal information while held. Allow a tap to keep an interactive panel open for scrolling or editing. Defer narrow-window layouts.

[Project goals](AGENTS.md) · [Navigation and construction U1–U2](map-and-interface.md) · A31–A32, A81–A82.

### D18 · Local saves first, followed by iCloud sync

Commit each complete city locally so play and saving work offline. Synchronize automatically through the player’s private iCloud account and retry pending uploads after interruptions. When devices make competing changes, preserve both complete versions. Let the player choose which to continue, retain both as independent cities or defer the choice. This protects progress on each device and keeps each simulation state internally consistent.

[Persistence W3–W5](world-and-persistence.md) · [Saved cities U6](map-and-interface.md) · A28, A30, A38–A42, A83–A85.

### D19 · Standalone Swift simulation module

Manage the framework, tests and future app targets in one Xcode project so signing and distribution stay in Xcode. Share the `CitySimulation` scheme for local and automated tests.

Build one simulation module shared by the Mac and iPad apps. It owns game state, applies player commands, advances the simulation and provides snapshots and events. The host supplies elapsed play time and handles input, display, storage and iCloud. This lets us exercise the game rules and exact continuation in automated tests before either interface exists.

[Implementation and test plan](simulation.md#implementation-and-test-plan) · [Acceptance scenarios](acceptance-scenarios.md) · Cross-cutting checks A29, A36, A61–A63 and A77–A78.

### D20 · Require a crew on both coal plant loading connections

In LinCity 1.12.0, a failed north-side labor request still halves the transport's coal and adds pollution without delivering fuel. The west side leaves both unchanged. Apply the west-side rule to both connections so orientation cannot cause fuel loss or pollution from a failed load. Preserve west-first priority and round the plant's share up on successful loads.

[Electricity B4](buildings-and-resources.md#b4--electricity) · [A86](acceptance-scenarios.md#coal-plant-loading) · Reference `power.c` function `do_power_source_coal`.

### D21 · Animate map artwork from committed city state

Keep recognizable map sprite families in the replacement artwork and provide the original artwork as a separate Classic download. Choose stock and output variants from current state. Advance timed artwork with active play and preserve its timing in saves. Stagger farm seasons and power-line pulses by location so rendering does not draw from the simulation's random sequence. Keep one atlas for both maps and use a static image for each construction tool.

[Map appearance and animation](map-and-interface.md#map-appearance-and-animation) · [A87–A88](acceptance-scenarios.md#map-artwork).

### D22 · Count any day-40 steel shipment for the commune's steel-production campfire

On day 48 of each month, select the campfire loop if the commune shipped steel on day 40 and shipped coal or ore or took in waste on day 48. LinCity 1.12.0 also required steel to be the only transfer on day 40. Counting any successful steel shipment makes the campfire easier to see.

An older save can carry forward a recorded steel-only shipment. The next day-40 check records any successful steel shipment under the new rule.

[Map appearance and animation](map-and-interface.md#map-appearance-and-animation) · [A89](acceptance-scenarios.md#map-artwork).

### D23 · Show all crop stages in the farm rotation

LinCity 1.12.0 checked farm artwork every 300 days but held a single crop image for each year of its four-year rotation. Advance the replacement artwork every 300 days so players can see sowing, shoots, ripening and harvest. Artwork rotates the crops among four plots, with one plot resting each year. The simulation models farm output as food.

[Map appearance and animation](map-and-interface.md#map-appearance-and-animation) · [A87](acceptance-scenarios.md#map-artwork).

### D24 · Show empty material bays when pottery closes

Display `pottery0` from the failed supply check through the final closed day. Resume the working artwork after the next successful retry. LinCity 1.12.0 displayed `pottery1` during the closure. The simulation resets the internal cycle to frame 1 on shortage and waits 20 city days before trying again.

[Map appearance and animation](map-and-interface.md#map-appearance-and-animation) · [A90](acceptance-scenarios.md#map-artwork).

### D25 · Confirm bulldozing above 1,000 credits

Mac and iPad show the exact fee and wait for confirmation before bulldozing a site that costs more than 1,000 credits. This gives players a chance to catch an expensive removal while keeping routine demolition quick.

[Bulldoze controls](map-and-interface.md#running-the-ipad-app) · [A91](acceptance-scenarios.md#bulldoze-confirmation).

### D26 · Enforce transport tile capacities

LinCity 1.12.0 shares raw quantities between neighboring transport tiles. A road loaded with 16,384 ore can leave an adjacent track holding 8,192 even though the track's stated capacity is 4,096. Market exchange can then move that excess into a market and back up ore shipments from recyclers.

Keep raw-quantity balancing, with a hard per-resource limit on every track, road and rail tile. Leave stock that cannot fit in a smaller tile on tiles with room. Market exchange still uses relative capacities and can drain a pre-existing market surplus, with the receiving transport tile capped and no new surplus created by exchange. Keep existing waste-burning behavior at capacity. Road and rail wear converts goods and steel into waste only when the resulting waste fits.

When loading a rules-version 1 save, preserve the excess in a backlog on its transport tile. Return it to live inventory only as space becomes available. New snapshots save the backlog and use rules version 2.

[Distribution rules](buildings-and-resources.md#b3--distribution-and-trade) · [Acceptance cases A93–A96](acceptance-scenarios.md#transport-capacity).

### D27 · Drag straight lines of power lines and parks

Let players place multiple power line or park tiles with a single drag on Mac and iPad. Snap to the dominant axis of the drag, with horizontal as the tie-breaker. Reuse matching tiles for free and stop at the first obstruction. Apply the existing placement and credit rules per tile. An obstructed line can be confirmed up to the obstruction through the standard route preview.

[Construction controls](map-and-interface.md#u2--construct-and-demolish) · [A97](acceptance-scenarios.md#straight-line-construction).

### D28 · Use kiln smoke to show full pottery production

The original pottery help describes the lower kiln as a sign of full production. Alternating the two kilns on a timer made partial production look just as busy. Use the completed month shown in the activity bar to select the kiln. Smoke comes from the lower kiln after 100 productive days and the upper kiln otherwise. A blocked outlet or supply closure takes precedence. Retain production counts across shortages and close each month even during a supply closure. Keep the existing ten-stage pollution clock and the retry delay from D24.

[Map appearance and animation](map-and-interface.md#map-appearance-and-animation) · [A98](acceptance-scenarios.md#map-artwork).

### D29 · Make unpowered farm yields rise with staffing

LinCity 1.12.0 gave a four-job unpowered farm 34 food per day, below the 47 from a one-job farm. Give the four-job case the same 30-food baseline as the one-job case, bringing its harvest to 64. This makes greater staffing increase the unpowered harvest at every crew size.

[Production B5](buildings-and-resources.md#b5--production-and-services) · [A99](acceptance-scenarios.md#construction-and-supply) · Reference `engine.c` function `do_organic_farm`.

### D30 · Share large power requests across reachable grids

LinCity 1.12.0 requires one grid to fill an entire power request. At 200 residents an HL home needs 630 power for basic service, more than most early wooden windmills can supply. Nearby windmills can each have power left while the home goes without it.

Keep the first eligible grid that can cover the whole request. If none qualifies, count each reachable grid once and draw the same fraction of its remaining supply from each if their combined supply is sufficient. A request for 100 with 90 and 30 available uses 75 and 25. Allocate whole units by largest remainder, using provider order to break ties. If the combined supply falls short, record demand once across the eligible grids without drawing power. Industry still needs access through a substation.

[Electricity B4](buildings-and-resources.md#b4--electricity) · [A100](acceptance-scenarios.md#shared-power-requests) · Reference `power.c` function `get_power`.
