# Simulation requirements

The reference is the unpacked [LinCity 1.12.0 source](../resources/lincity-1.12.0/). File and function names in all five documents refer to that release. Requirements describe behavior inferred from active code. **Proposal** marks a Swift design choice and **Review** marks an unresolved compatibility decision. See [acceptance scenarios](acceptance-scenarios.md) for worked examples.

## S1 · The simulation clock

One step advances one day. A month has 100 days and a year has 1,200. A new city starts at day 0. The first update runs day 1, so the first month closes after 99 steps. Preserve the distinction between closing a period and opening the next one.

| Order | At the new day number d | Required work |
|---|---|---|
| 1 | Every step | Increment time. Zero daily population, hunger, unemployment and market counters as defined in `stats.c`. At multiples of 100 reset monthly totals. At multiples of 1,200 also reset annual accounts. |
| 2 | Every step | Settle the previous power supply, losses and demand. Start new generation and demand counters. Sample whether the power overlay is active and apply its daily electricity demand once before building updates. See [B4](buildings-and-resources.md). |
| 3 | Every step | Shuffle the X and Y index arrays. Visit rows in Y order and columns in X order. Dispatch using the current group. Skip bare land and occupied continuation cells. |
| 4 | Every step | Accumulate daily results into the month. Apply the following events in table order. |
| 5 | d mod 1,200 = 0 | Assess sustainability, decay pollution death, starvation death and unemployment histories by 1%, update university intake and remap power. |
| 6 | d mod 2,400 = 9 | Attempt a random fire if technology exceeds 22,000. |
| 7 | d mod 300 = 75 | Clear and rebuild fire, health and cricket coverage from supplied facilities. |
| 8 | d mod 500 = 85 | Reassess shanties if technology exceeds 110,000. |
| 9 | d mod 100 = 99 | Close the month, including population, technology and unnatural death costs. |
| 10 | d mod 1,200 = 1,199 | Close the financial year using the just-completed monthly results. |
| 11 | d mod 14 = 3 | Disperse pollution. |

Evidence — `simulate.c` functions `do_time_step`, `simulate_mappoints`, `do_periodic_events` and period updates, `stats.c` initialization and accumulation, `lin-city.h` calendar constants.

### Simulation speeds

Each game year contains 1,200 daily steps. Use these initial targets for unpaused play on Mac and iPad.

| Speed | Seconds per game year | Daily steps per second |
|---|---:|---:|
| Slow | 60 | 20 |
| Medium | 20 | 60 |
| Fast | 1 | 1,200 |

Allow developers to override each duration independently with a positive, finite value in seconds per game year. Derive the step rate from that duration. Preserve fractional timing across updates and allow multiple ordered steps per rendered frame. At Fast, each step takes 1/1,200 second, so rounding to whole milliseconds would produce a zero delay. Keep all daily updates and the calendar intact at every speed. See [D15](decisions.md).

### True pause

Honor pause at a complete step boundary. A manual pause lasts until the player resumes. Blocking dialogs, market or port configuration and route planning each temporarily suspend simulation. Run the clock only when all temporary suspensions have ended and manual pause is off. Restore the prior speed when play resumes. Freeze gameplay timers, including the fire spread grace period. Discard elapsed paused time so resuming at any speed starts with the next ordinary step and no backlog.

Apply player commands between steps. Construction and demolition immediately update the map, treasury, registries, connections and displaced population as applicable. Inspection reflects these edits immediately. Production, resource transfers, daily power charges, population updates and scheduled events wait for their next simulation step. A redraw, save, sync or dismissed dialog cannot trigger a step. See [U5](map-and-interface.md).

## S2 · Order and randomness

Updates change shared state immediately. A later consumer may use food delivered earlier that day. A later tile may already have changed group. Preserve the separate axis permutations, market ordering and resource competition. Random inputs also affect terrain, migration, mortality, fires and pollution. The original seeds the C random generator from wall time.

### Deterministic execution

For a given rules version, the same starting snapshot, ordered commands at the same step boundaries and gameplay timer inputs must produce identical simulation state and events after every step on Mac and iPad. New cities with the same seed and starting options must reproduce the same world and initial generator state.

- Use a reproducible simulation random number generator for world creation and gameplay. Define stable draw order, range sampling and shuffling. Saving, loading, synchronization, camera changes and visual effects consume no simulation draws.
- Keep arithmetic, traversal and tie-breaking consistent across devices. Collection iteration order and task scheduling must never decide which consumer receives a scarce resource.
- Supply elapsed active play time explicitly for gameplay timers such as the fire grace period. For replay, supply the same elapsed intervals at the same boundaries. Rendering frequency and time spent away from the city cannot advance those timers.
- Restore the exact generator position and visit order before the first resumed command or step. See [W3](world-and-persistence.md) and [decision D08](decisions.md).

Evidence — `main.c` call to `srand`, `engine.c` function `shuffle_mappoint_array`, `market.c` function `shuffle_markets`, [resource flows](buildings-and-resources.md).

## S3 · Population and welfare

- Track housed residents per residence, the unhoused pool, births, peak population, deaths by cause, unemployment, hunger and evacuations. At month close, housed population is accumulated daily population divided by 100 with integer truncation. Update peak using this average plus the pool. If the pool exceeds 100 and a draw from 0–999 is below its size, subtract ten. Clamp the pool at zero.
- Process pollution and normal mortality before births. Prior fed and employed flags permit a birth attempt. A previously unfed occupied home records the current simulation day in `lastStarvationDay` and risks deaths. This optional value starts as `nil` for each new residence. Refresh it on each starvation event and retain it through recovery. A replacement home starts with its own empty history. Today's food request changes the next assessment. Health, cricket and fire coverage affect household outcomes.
- LL, ML, HL, LH, MH and HH have crowding thresholds of 50, 100, 200, 100, 200 and 400 respectively. Move one excess resident to the pool during the crowding check. Then count residents, request power and food, offer labor, seek goods if employed and evaluate migration. Preserve each class's distinct birth, mortality and desirability modifiers. Losing previously available power carries an extra penalty.
- Shanty pressure depends on the pool after credit for communes. Compare the target with the existing count, add or remove incrementally and allow occasional random removal. Shanties consume supplies, reduce tax bases and pollute.

Evidence — `engine.c` functions `do_residence`, `update_shanty`, `do_shanty`, `simulate.c` function `end_of_month_update`, `stats.c` function `add_daily_to_monthly`.

## S4 · Technology

1,000,000 technology units represent 100%. At month close, add two when technology is at or below 11,000. Above that, subtract the population-dependent loss in `end_of_month_update`. For technology T and monthly population sum P, the first loss is T / 500 × (1 + P / (100 × 120 × 300)). Truncate the resulting balance. If it still exceeds 1,000,000, apply a second loss to the excess with 400 in place of 300. Record the highest level. Keep values above 100% possible.

Schools, universities, monuments and port trade can contribute technology. Recompute university intake at year start as the lesser of 100 and integer 20 × schools / universities, or 50 with no universities. Restore the saved intake on load under [D08](decisions.md). A midyear school closure must have the same effect whether or not the player reloads. A supplied university consumes inputs even on days above its intake cutoff. It awards four points when the day modulo 100 is at most the intake. Building availability and built-in efficiency follow [B1 and B5](buildings-and-resources.md).

Evidence — `simulate.c` month and year updates, `engine.c` functions `do_school`, `do_university`, `do_monument`, `do_port`, `lin-city.h` technology constants.

## S5 · Annual accounts

Charge construction and demolition immediately. Accumulate taxable activity and running costs through the year. Preserve the order below and retain last year's breakdown across the new-year reset. Divide integer amounts toward zero.

1. Credit income and coal taxes at default rates of 8% and 20%. Calculate goods tax at 1%, then add the truncated product of that tax, the goods rate and technology divided by 2,000,000. Apply the current rates restored from a save.
2. Credit export revenue after subtracting one tenth of the excess above **each** crossed threshold in `ex_tax_dis`. Port revenue carries fractional units forward.
3. If the balance after revenues is negative, charge 15 per complete 1,000 of debt, capped at 1,000,000. Include interest with universities, recycling, deaths, health, rocket pads, schools, windmills, fire services and cricket. Scale health and fire costs with the integer technology bands and multipliers in `end_of_year_update`.
4. Deduct unemployment, transport and imports at default rates of 15%, 14% and 1%. Clamp the resulting treasury to ±2,000,000,000.

Evidence — `simulate.c` functions `initialize_tax_rates`, `end_of_year_update`, `stats.c` functions `init_yearly`, `init_lastyear`, `engine.c` function `do_port`.

## S6 · Environment and emergencies

Pollution affects mortality. Interior values above ten transfer an integer sixteenth in a weighted random direction or lose two on the dissipation branch. Edge treatment divides by 64. A park reduces its own pollution by one on even days when above ten. Preserve the order of in-place updates.

Resolve an ignition target to its building origin. Apply its fire chance and reject ignition under fire coverage. Burning and recovery counters start at randomized offsets of 0–1,199 and 0–1,999 and advance past thresholds of 6,000 and 12,000 respectively. After a 15-second real-time grace period, each burning update has a 1-in-150 chance to attempt ignition in a random cardinal direction. Only unpaused play counts toward the grace period. Keep this gameplay timer independent of rendering.

Evidence — `engine.c` functions `do_pollution`, `do_parkland`, `do_random_fire`, `do_fire`, `lin-city.h` fire and pollution constants.

## S7 · Sustainability and evacuation

Evaluate six independent streaks. Announce sustainability when all qualify, suppress duplicate announcements until eligibility lapses, and continue play. Make evaluation independent of whether the chart is visible.

| Streak | Years | Condition |
|---|---:|---|
| Extraction and landfill | 180 | No reset from coal or ore extraction or tip intake logic. A connected non-full tip can reset this even with zero waste. |
| Port | 180 | No positive import or export value. |
| Money | 60 | Balance at least as high as the preceding annual sample. |
| Population | 60 | At least 5,000 and within ±2.5% of the recorded baseline (integer baseline / 40). Rebase on failure. |
| Technology | 120 | At least 500,000 and at most 1% below the tracked high (integer high / 100). Update the high on gains and rebase on failure. |
| Fire | 60 | Every third year add three or reset to zero. Require coverage at every relevant origin except bare land, water, lines, ore mines, rockets, monuments and burnt cells. Skip continuation cells. |

Both limits are inclusive. Use integer division to round each tolerance down to whole units. [Decision D11](decisions.md) follows the executable rules where the help and comments disagree.

A completed pad requires a launch decision. Count attempts and mark the pad flown. Failure occurs if the first draw in 0–999,999 exceeds technology or the next draw in 0–99 exceeds 15 × attempts + 25. Failure clears consecutive successes and can start fires. The first five consecutive successes are unmanned. The sixth and every subsequent consecutive success evacuate up to **1,000 people** per flight.

1. For each successful evacuation flight with housed residents, use the simulation random stream to choose one occupied residence uniformly. Count each building once. Skip this draw when all residences are empty.
2. Starting there, visit homes in row order from left to right and top to bottom, wrapping at the end of the map. Board one person from each occupied home per pass. Repeat in the same cyclic order, skipping empty homes. Stop immediately when seat 1,000 fills, even midway through a pass.
3. Once all homes are empty, fill any remaining seats from the unhoused pool. A partial final flight carries everyone left.
4. Increase cumulative evacuations by the actual passenger count. Recount remaining residents across the whole city, including homes beyond the stopping point. Declare evacuation complete exactly when both the current resident count and the pool are zero, including an exactly full final flight.

See [decision D07](decisions.md) and `help/rocket.hlp` for the capacity rule.

Evidence — `simulate.c` functions `sustainability_test`, `sust_fire_cover`, `screen.c` function `do_sust_barchart`, `help/sustain.hlp`, `engine.c` functions `do_tip`, `launch_rocket`, `remove_people`.

## Implementation and test plan

[D19](decisions.md) establishes the module boundary. The [acceptance scenarios](acceptance-scenarios.md) define expected outcomes. For an intentional departure from the C source, follow the approved decision and cite it in the corresponding test.

### Module boundary

Use Swift 6.4 in `LinCity.xcodeproj` with the `CitySimulation` framework and a Swift Testing target named `CitySimulationTests`. The shared scheme targets macOS 27 and iPadOS 27. Run the same deterministic fixtures on both platforms.

| Responsibility | Contract |
|---|---|
| State | One owner mutates each city in a defined order. Use typed values for coordinates, building identity, inventories, accounts, timers and random state. Keep platform UI objects and shared mutable globals out of the model. |
| Inputs | Create a city from options and a seed, restore a validated snapshot, apply ordered commands between steps and advance using explicit active time. Separate a single-day update from pacing so tests can exercise both. |
| Outputs | Return command results, rejection reasons, ordered events, read-only inspection and overlay data, and a versioned snapshot. Reading or previewing must leave the state and random stream intact. |
| Host | Translate input into commands, provide time and suspension events, render results and persist snapshots. Keep SwiftUI, Metal, file operations, account handling and iCloud outside the library. |

### Implementation sequence and scenario coverage

Each row assigns a primary verification stage. For mixed scenarios, exercise the simulation assertions in the framework tests as soon as the rule exists. Keep the remaining checks open until verified on the required platforms. Run all earlier checks after each stage.

| Stage | Deliverable and exit check | Primary cases |
|---|---|---|
| 1. Clock and reproducibility | Establish typed state, a versioned seeded generator, explicit clock inputs, pause reasons, calendar boundaries and a test fixture for a bare city. Implement the initial month-close technology rule. Verify day 99 versus 100, fractional pacing, pause and repeatable step order. | A01, A06, A77–A78 |
| 2. World and commands | Define the building catalog and footprints. Generate terrain and both starts, then implement ownership, placement, demolition, prices, credit, availability and route previews. Share validation between preview and commit. Check the last valid site, retry behavior and unchanged state on rejection. | A12–A18, A27, A32, A46, A50, A64–A67, A74–A76 |
| 3. Resources and power | Implement local inventories, market and transport transfers, port permissions, grid mapping, generation, losses, demand and the overlay charge. Check exact stock boundaries, rounding, failed withdrawals, disconnected networks and trade direction. | A19–A23, A33–A34, A43, A45, A52–A55, A86 |
| 4. City life and accounts | Connect homes, farms, mines, workshops, industry, education, services, waste and trade to the daily dispatcher. Implement population, technology, inventory history, taxes, expenses and annual settlement. Verify a working village through a year boundary. | A02–A05, A07, A24–A26, A35, A49, A71 |
| 5. Environment and outcomes | Complete pollution, coverage, fires, shanties, sustainability, rocket construction and evacuation. Verify event order, exact thresholds, partial flights and pauses during active timers. | A08–A11, A47, A57–A60, A68–A69 |
| 6. Exact continuation | Expand snapshot coverage throughout stages 1–5. Now validate the complete snapshot and compare uninterrupted play with restored play across a year, an active fire and a launch. Repeat with the same inputs on iPad when available. | A29, A61–A63 |
| 7. Storage and sync integration | Exercise snapshot validation and round trips in memory first. In the host, test local commits, write failures, accounts, retries and conflicts with controlled storage failures, then verify real Mac–iPad iCloud transfers. | A28, A30, A37–A42, A44, A48, A51, A56, A70, A83–A85 |
| 8. Native interaction | Verify selection, speed controls, temporary suspensions, native panes, log, picker and input workflows on Mac first and iPad afterward. Complete the UI portions of earlier cases, including preview costs, overlays, trade controls and launch feedback. | A31, A36, A72–A73, A79–A82 |

### Stage 1 verification

The bare-city tests pass on macOS 27 in Debug and optimized Release. The simulation starts at Medium unless the caller selects another speed. SplitMix64 v1 supplies the seeded random stream. The in-memory round trip uses JSON as a test encoding and leaves the on-disk format open.

| Cases | Verified in the framework | Still to verify |
|---|---|---|
| A01, A06 | First month close, next month's first sample and technology on both sides of the threshold | Repeat on iPad |
| A77, A78 | All three speeds, uneven frame intervals, override, pause, resume and reset | Native controls and device throughput on Mac and iPad |
| D08 regression | Restore a paused city just before month close and compare full state after another 1,200 days | Extend as world, commands, events and timers arrive |

### Stage 2 verification

All 32 tests across stages 1 and 2 pass on macOS 27 in Debug and optimized Release. The framework covers the simulation portions of all 18 stage 2 scenarios.

| Cases | Verified in the framework | Still to verify |
|---|---|---|
| A12–A18, A46, A50 | Availability and pricing, credit, ownership, registries, river access, ore and landfill checks, paused inspection and demolition | Native inspection, tool feedback and warnings |
| A27, A66–A67 | Both starts, village stocks and layout, final allowed attempt and fresh terrain after failure | Compare the same seeds and retry inputs on iPad |
| A64–A65 | All 9,604 interior positions, outer edges and last valid farm origin | Zoom and preview rendering |
| A32, A74–A76 | Reuse, overwrite charges, blocked prefixes, adjustment, cancellation, price changes and pause restoration | Mac and iPad drag and confirmation workflows |
| D08 regression | Restore an edited village with retained tool availability and compare the next 1,200 days | Extend replay as production and distribution arrive |

Terrain and village placement share a dedicated SplitMix64 v1 stream derived from the city seed. Terrain retries advance that stream continuously. The daily traversal stream keeps its stage 1 sequence. Snapshots include both states. The provisional search limit is 90 candidates per terrain. A pending route and its temporary suspension stay local to the interaction.

### Stage 3 verification

All 54 tests across stages 1–3 pass on macOS 27 in Debug and optimized Release. The framework exercises the simulation portions of all 14 stage 3 scenarios.

| Cases | Verified in the framework | Still to verify |
|---|---|---|
| A19–A22 | Market range and stock thresholds, taxable withdrawals, waste, combined transport withdrawals and averaging remainders | Connect production and households in stage 4 |
| A23, A45 | Line losses, prior demand, grid status, provider fallback, local shortages and the provisional one-unit overlay charge | Playtest the rate with a working economy |
| A33–A34, A43 | Paused inspection, coal survey bands and cost, single daily charge across both views at different speeds and frame intervals | Native confirmation, rendering, zoom and window changes |
| A52–A55 | Two-way market exchange, automatic waste, direct trade, per-owner settings and independent port directions | Native trade controls on Mac and iPad |
| D08 and A44 regression | Restore pending generation, market order, trade remainders, search cursors and paused overlay activation in memory | Cross-device restoration |

**Grid edits.** An unchanged connected component keeps its counters through map edits. A changed component starts with fresh counters and carries forward pending generation from its surviving sources. This prevents splits or mergers from duplicating production. Grid membership is checked against the restored world during decoding.

**Coal loading (A86).** Both connections follow [D20](decisions.md#d20--require-a-crew-on-both-coal-plant-loading-connections). Tests cover missing, insufficient and sufficient labor, including rounding an odd coal load.

### Stage 4 verification

All 77 tests across stages 1–4 pass on macOS 27 in Debug and optimized Release. The framework exercises the simulation portions of all 11 stage 4 scenarios.

| Cases | Verified in the framework |
|---|---|
| A02–A03 | Revenue before interest, expenses, day 1,199 settlement and day 1,200 reset with the previous report retained |
| A04–A05, A35, A71 | Population peak before departures, prior-day hunger, residence-wide welfare bands and starvation history through recovery and replacement |
| A07 | University intake, research inputs above the cutoff and exact restoration after closing a school midyear |
| A24–A26 | Farm staffing and construction bonus, service boundaries and stock checks, connected landfill intake including zero waste |
| A49 | All 240,000 days of landfill aging with permanent flags and individual ore reserves preserved |

The integration tests cut and reconnect a farm–market–track–home supply route, then separately restore a working village on day 1,198 and compare each step through day 1,201. Monthly records include scaled market inventory totals, population, hunger, unemployment, treasury, technology and the pool. Annual reports preserve the expense breakdown, trade and extraction activity.

Workshop pollution follows the original animation intervals using active simulation time. The engine stores cycle progress, freezes it during pause and resumes it on restore. Native overlay rendering, reports and iPad replay remain open. Stage 5 adds pollution dispersal, fires, shanties, sustainability and evacuation.

### Stage 5 verification

All 94 tests across stages 1–5 pass on macOS 27 in Debug and optimized Release. The framework exercises the simulation portions of all 11 stage 5 scenarios.

The simulation queues dated events for fires, sustainability, launch readiness, flight results and evacuation completion. The host can inspect pending events without changing the city and consume them with `takeEvents()`. A ready pad waits for an explicit `launch(at:)` command. Deferring leaves it available without repeating the readiness event.

| Cases | Verified in the framework |
|---|---|
| A08, A47 | Park threshold, coverage at the owner, spread order, burn and recovery limits, pause at day 98 and exact active-time grace after restoration |
| A09–A10, A68–A69 | Inclusive population and technology limits, rebasing, three-year coverage checks, qualification, loss and requalification without duplicate announcements |
| A11, A57–A60 | Successful and failed launches, incident ordering, one starting-home draw per occupied flight, a strict 1,000-seat limit and completion on full and partial flights |

Additional checks cover pollution dispersal, shanty placement and consumption, annual interruptions, changing speeds during a fire and replaying a paused launch after two in-memory restores. The original rocket pad credits different goods quantities for smaller deliveries. The Swift simulation preserves those amounts and the running cost of a ready, unflown pad. A failed launch reports the failure before reporting fires at impact locations.

Native incident navigation, dialogs, charts and flight feedback remain open.

### Stage 6 verification

The framework captures a [versioned snapshot](world-and-persistence.md#w4--native-save-format) between steps. The replay tests compare logical state, emitted events and the next draw from copies of the random generators. They stop at the first divergent day.

| Cases | Verified on macOS | Still to verify |
|---|---|---|
| A29 | Restored day 1,198 with pending generation, rocket construction, survey and trade settings. Repeated construction and demolition through annual settlement. | Restore in a different window |
| A61 | Two villages with seed `0xA61` matched at creation and on each of 100 days despite extra inspections and different frame intervals. | Compare Mac and iPad runs with camera movement |
| A62 | Restored with 12.5 seconds of fire grace left. Two homes competed for food on one track. All 1,200 daily comparisons matched through fire spread and year close. | Restore the Mac snapshot on iPad and compare the same steps |
| A63 | Two restores while paused preserved the launch result, residents by home and subsequent random stream. | Repeat on iPad |
| A30, A48, A70 | Invalid candidates left the current city usable. Paused edits, fractional time and starvation dates survived a round trip. | Host file recovery and interface behavior |

The iPad simulator build uses the 27.2 SDK with a 27.0 deployment target. Running the tests requires an iPadOS 27 runtime or device.

#### Performance baseline

On the development Mac, an optimized Swift build (`-O -whole-module-optimization`) advanced seed 123 by one second at Fast. Each simulation timing covers one 1,200-day run. The dense fixture starts with 64 blocks, each containing one stocked market, two farms, eight medium-low residences with 50 people each and 12 track tiles. Snapshot times are medians of three in-memory runs after capture. Decode includes validation. Each decoded snapshot equaled the original.

| Initial city | Time per year | JSON bytes | Encode / decode | Binary plist bytes | Encode / decode |
|---|---:|---:|---:|---:|---:|
| Bare | 0.22 ms | 926,285 | 28 / 32 ms | 425,451 | 43 / 64 ms |
| Village, 54 buildings | 96 ms | 960,162 | 29 / 34 ms | 440,464 | 46 / 67 ms |
| Dense, 1,472 buildings | 3,191 ms | 1,900,564 | 56 / 63 ms | 839,435 | 96 / 118 ms |

This initial dense case exceeded the one-second Fast budget. JSON had lower latency in these samples. Binary property lists used less than half the space.

#### Fixed grids and background simulation

Each world owns two contiguous, row-major 100×100 grids with copy-on-write storage. One stores cell structs, including terrain, ownership, reserves, pollution and service coverage. The other uses 20,000 bytes of 16-bit indexes to locate building records by origin. Occupied origins share a compact array of building structs. Removing a record moves the last record into its slot and updates that origin's index. Slot order has no gameplay meaning. The native version-one save still stores position and building pairs and rebuilds the index on load.

Dense cities without fires or shanties scan the index in shuffled row and column order. Sparse cities and mid-day fire updates use the same ordering by rank. Transfers update inventories in place and calculate perimeter positions as needed. The complete dense city matched pre-change snapshots at days 0, 1, 100, 600 and 1,200, including random generator state.

Median seconds for the first 1,200 days over three runs on the M1 Max development Mac, using the same seed and dense fixture as above:

| Run | Before | After |
|---|---:|---:|
| Optimized simulation alone | 3.14 | 0.90 |
| Release Mac app with both Metal maps | 3.38 | 1.09 |

The hosted measurement ran from the initial clock sample through completion of the year's simulation work with a 1,602×1,684 main map and a 514×514 overview. It excludes the final display flush. The app remains slightly above the one-second Fast target. Sustained play and iPad performance need separate measurement.

### Stage 7 verification

The shared scheme builds `CityStorage` as a separate framework for the host. The macOS tests use real temporary directories and a controlled private cloud service. They exercise the same archive, automatic worker and revision handling as the CloudKit adapter. See [host integration and device checks](world-and-persistence.md#host-integration).

| Cases | Verified in automated tests | Still to verify |
|---|---|---|
| A28, A38, A40 | Automatic retry, round trip with a partial monument and survey, rename, offline restart, lost acknowledgement, duplicate inventory and protected open session | Live iCloud and switching in the interface |
| A30, A37, A41, A83 | Filesystem write failure, successful retry, restart, malformed local and downloaded saves, future format rejection and exclusion of legacy files | Native save list and error presentation |
| A39, A84, A85 | Competing farm and market saves, restart after deferral, older choice, recovery from history and independent progress after keeping both | Conflict controls and propagation through a live account |
| A42 | Account isolation, blocked uploads, original account recovery and first launch without an account | Real sign-out and account change |
| A44, A48, A51, A56, A70 | Transfer of pause, demolition, overlay charges, former landfill reserves, trade direction and optional starvation dates | Repeat on Mac and iPad with native inspectors |

The iPadOS 27 simulator build includes the storage framework and tests. Signed host integration and live CloudKit transfers remain open.

### Stage 8 verification on macOS

The shared `LinCity` scheme runs the Mac app and its hosted Swift Testing suite. The `CitySimulation` scheme remains independent and runs the simulation and storage suites. Use both schemes when testing changes across the boundary.

| Cases | Mac verification |
|---|---|
| A31, A32, A36 | The camera test checks all 16 cells of a farm, anchored zoom and coordinate conversion. Native pointer events distinguish panning from placement. A blocked route waits for confirmation. Each speed matches a 100-step reference run. |
| A72, A73, A82 | A 30-second interruption leaves a fire timer unchanged. Nested suspension and trade edits preserve pause state. A pointer test constructs and selects a market and changes its coal setting while paused. |
| A79–A81 | The hosted window test checks all sidebar combinations, viewport size and retained selection, tool, overlay and simulation state. It attaches a window image to the Xcode test result. Catalog checks cover all building choices and every connection mask for water, power and transport. |
| A44, A48 | Saving and reopening through the Mac host preserves pause, map focus and power monitoring. |

Run `xcodebuild -project LinCity.xcodeproj -scheme LinCity -destination 'platform=macOS' test`. Add `-configuration Release ENABLE_TESTABILITY=YES` to test optimized code. For an ordinary Release build use `-configuration Release build`.

The hosted Metal tests read back the production shader’s output at 1× and 2× scale. They compare the farm footprint with the original sprite, verify the layer colors on both maps and check the route prefix and obstruction. They also verify buffer reuse across camera changes and that drawing leaves simulation state untouched. The window test checks frame submission on each surface. It includes GPU readbacks in its attachment because AppKit bitmap capture skips Metal layers.

Manual checks remain for hardware gestures, keyboard focus, VoiceOver, log navigation, live iCloud account transitions and cross-device workflows. The iPad app shares the engine, game session, Metal renderer, artwork, reports and save library with the Mac.

### iPad verification

Use the shared `LinCityPad` scheme for the touch app and its UI tests. Run the `CitySimulation` scheme on the same simulator for the engine and storage tests. The iPad mini simulator running iPadOS 27.2 passed the 115 engine and storage tests. The touch tests check landscape sizing, momentary and pinned reports, construction list and map drags, tap suppression, blocked drops, pinch zoom, double-tap reset, category dismissal, tool selection, layer selection, overview controls and playback. Xcode attaches village, construction and report screenshots to the result.

Check both landscape directions on a physical mini, particularly two-finger navigation, visibility around the home indicator and map detail under Liquid Glass. Device signing, live CloudKit transfers and sustained performance need a provisioned device.

### How to test each stage

1. **Start with the documented example.** Name tests by scenario ID and behavior. Build the smallest valid city that expresses the starting state. For an “Invoke” case exercise the production rule in isolation. For a “Step” case use the full dispatcher. Use the public command interface for player actions. Keep fixture construction in the test target.
2. **Make failures reproducible.** Use fixed seeds, controlled draws where a scenario specifies them, and a simulated clock. Record the seed, day, ordered commands, elapsed intervals, visit order and first differing field or event. Use independent expected values from the requirements. Avoid generating expected results with the code being checked.
3. **Check interactions.** After stage 3 connect a farm, market, track and residence as the first small working economy in stage 4. Cut a supply route, exhaust stored inputs and reconnect it. Check stock movement, household state and accounts together. Add focused regression cases for uncovered rules, especially industry input shortages, shanties, fire spread and port accounting.
4. **Replay and restore.** At each milestone capture a snapshot between steps, encode and decode it in memory, resume and compare state and events against the uninterrupted run. Vary frame batching and read-only queries while preserving command boundaries and gameplay timer inputs. Compare logical fields including generator position, traversal order and pending transfers. Exclude presentation and sync metadata.
5. **Check performance separately.** Measure release builds on a bare world, a village and a dense city. Record time per 1,200 steps and snapshot cost. Fast requires 1,200 steps per active second. A77 verifies scheduling with a controlled clock. Actual device throughput needs a separate measurement. Profile before optimizing and rerun the deterministic suite after each change.

### Completion criteria

Select the shared `CitySimulation` scheme and press ⌘U after each increment. Run the full suite with Release optimization before integration. From the repository root, run both configurations with these commands.

```sh
xcodebuild -project LinCity.xcodeproj -scheme CitySimulation -destination 'platform=macOS' test
xcodebuild -project LinCity.xcodeproj -scheme CitySimulation -destination 'platform=macOS' -configuration Release ENABLE_TESTABILITY=YES test
```

Track each acceptance ID by layer with its result and any outstanding device check. The engine is ready for app integration when its applicable assertions pass, a restored city matches an uninterrupted 1,200-day run, and the library builds and runs without an app, display or iCloud account. Report pending device checks separately. Close a scenario only after all its required observations pass.

Two tuning assumptions remain provisional. Exercise A45 using one overlay unit per grid per active day and parameterize the village attempt limit for A66–A67, initially 90. Keep both values visible in test fixtures until playtesting settles them.
