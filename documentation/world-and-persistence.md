# World and persistence requirements

World behavior follows the [reference source](../resources/lincity-1.12.0/). LinCity Rebuilt owns its save format and synchronizes saved cities across the player’s Macs and iPads.

## W1 · Map and ownership

Store a 100×100 world indexed 0–99 on both axes. The buildable interior is 98×98. Every cell of a building or transport route must lie within coordinates 1–98 inclusive on both axes. Reserve rows and columns 0 and 99 for terrain, pollution and neighbor calculations. Apply these limits at every zoom level. Clipping a preview to the screen must never shrink the building.

Each cell has a type, associated group, population, flags, coal and ore reserves, pollution and seven group-dependent integer fields. Distinguish a building's identity from changes to its visual type. The upper-left cell owns a square building. Each other occupied cell records the origin in its first two fields. Preserve additional data on those cells, including port trade history. Resolve any selection to the same owner and simulate the building once. Ordinary clearing resets occupancy, temporary flags and local working state while preserving pollution, reserves and landfill history.

Each cell starts with a separate Boolean `wasLandfill` set to false. Set it across the entire declared footprint when a landfill is built. It stays true after the site returns to grass, through subsequent construction and clearing, and across saves and device synchronization. Store it independently of ore quantity and building ownership. See [B2](buildings-and-resources.md).

Evidence — `lin-city.h` map definitions, `geometry.c` function `adjust_main_origin`, `shrtypes.c` functions `set_mappoint`, `set_mappoint_used`, `simulate.c` function `clear_mappoint`, `engine.c` function `do_port`.

## W2 · Starting a city

Offer a bare board and a random village. Begin at day zero with zero treasury and technology, an unsurveyed map, zero pollution and a pool of 100 people. Initialize the accounts, history, facility registries and tool availability for the new city. Generate coal deposits, river terrain and ore reserves before placing a settlement. Reconnect transport after setup.

- **Terrain.** Coal generation makes 20 five-position runs in a random nonzero neighboring direction. Each position adds 0–9,999 units, so deposits can overlap. The river starts near the middle of the bottom edge. Keep river-connected water distinguishable from isolated water for ports. Set ore to 1,000 per cell, including water. A coal survey reveals deposits once for 1,000,000.
- **Bare board.** Start near (50, 50) with the entire population in the pool and no player buildings.
- **Village.** Choose clear land near water and frame the settlement. Two ML residences each start fed and employed with 50 people. The pool remains 100. Include two farms, two markets, six communes, one pottery and connecting track. The first market has 2,000 food, 10,000 jobs, 100 coal and 10,000 ore. The second has 2,000 food and 8,000 jobs. Starting buildings incur no purchase charges.
- **Village placement attempts.** Count every candidate site examined, including sites rejected for lack of nearby water, obstructed land or a footprint outside the buildable interior. Accept the first valid site, including one found on the final allowed attempt. If the limit is exhausted, discard that terrain, regenerate the entire map and start a fresh attempt count. Apply this search only to the village start.
- **Deterministic retries.** Continue from the advanced world-generation random state across retries. Reset map cells, reserves, facility registries and counts for each new terrain. Install the village only after a valid site is found. The same seed, options and rules version must produce the same retry sequence and starting city on both platforms.
- **Proposed limit.** Start with 90 candidates per terrain, following the original `random_start` watchdog value. The original loop can continue indefinitely after the counter expires.

Evidence — `help/newgame.hlp`, `lchelp.c` new game actions, `simulate.c` functions `clear_game`, `new_city`, `coal_reserve_setup`, `setup_river`, `ore_reserve_setup`, `random_start`, `quick_start_add`, `engine.c` functions `connect_rivers`, `do_coal_survey`.

## W3 · Continuing a game

A player must be able to save a city and resume it on Mac or iPad. Take a consistent snapshot between steps. Preserve the following information across a native save and load.

| State | Required continuity |
|---|---|
| World | Cell ownership, terrain, reserves, per-cell `wasLandfill` flags, pollution, inventories, service flags, each market’s exchange toggles and each port’s import and export settings, construction technology, progress, local counters, population and each residence’s optional `lastStarvationDay`. Preserve the distinction between `nil` and day zero. |
| Economy | Day, treasury, rates, current period accumulators, prior year results, trade remainders and historical series |
| Population and progress | Pool, monthly totals, birth and death data, unemployment, peaks, technology, unlock state, survey, launches, consecutive successes, evacuation total and sustainability streaks with their reference values |
| Supply | Market and provider order, pending generation and demand, power overlay activation for the next daily charge, resource distribution state required by the next step |
| Randomness and ordering | Generator algorithm and version, complete internal state of every simulation random stream, axis permutations, rotating resource search positions and any other ordering state that affects future steps |
| Clock | Restore a paused city paused, with its previous speed and remaining gameplay timer durations. Time spent saving, syncing or away from the city does not count toward simulation progress. |
| Player context | City identity, map location and relevant progress notifications. Fit the restored camera to the current display. |

**Exact continuation.** Capture all state at the same boundary, including any already accepted commands awaiting execution. Restoring the snapshot must reproduce the next random draw and all subsequent simulation outcomes under the same inputs. The initial seed alone cannot identify the current generator position. Restore pending supply, timers and ordering before processing input. Rebuild derived indices only if doing so preserves these values and consumes no random draws. Visual animation clocks may restart independently.

**Save validation.** Validate a complete candidate before replacing a running city. Reject invalid dimensions, unknown types, dangling ownership, out-of-bounds registries and truncated data with an actionable error. A failed save must leave the previous valid file usable.

The legacy loader recomputes groups, market inventory, housed average, shanty and commune counts, university intake, technology-dependent output and the power map. It resets animation times and selects track. It omits full random state and several in-progress accounts. Native saves retain these values for [exact continuation under D08](decisions.md). See [S1–S5](simulation.md) and [B3–B4](buildings-and-resources.md).

Evidence — `ldsvguts.c` functions `save_city_raw`, `load_city`, `reset_animation_times`, `stats.c` function `init_inventory`, `ldsvgui.c` save and load actions.

## W4 · Native save format

The game reads and writes only its own versioned save format. Original LinCity saves and scenario files are outside the supported formats in both directions. The bundled files serve solely as historical research material.

Represent the city with named, typed Swift values that express the meaning of each field. Keep the on-disk representation independent of memory layout, rendering resources and device dimensions. The same snapshot must load on Mac and iPad. Identify the format and schema version before decoding a city. Preserve the original snapshot if validation or migration fails. A device encountering a newer unsupported version must leave it intact and explain that a newer app is required.

Use Swift `Codable` records for the snapshot and its metadata. Choose the concrete encoding after measuring representative cities for size and save/load time. Keep the encoding independent of the synchronization service.

Capture a completed step or paused edit with `try SimulationSnapshot(city)`. The envelope identifies `org.lincity.CitySimulation`, schema version 1 and simulation rules version 2. Rules-version 1 saves continue under the new rules and preserve over-capacity transport stock in a backlog that drains as each tile has room. Decode the envelope before replacing the active city with its `simulation` value. Unknown versions fail before payload decoding. Validation checks the map and ownership, facility registries, grid topology, timers, traversal order, resource searches, accounts, reports and outcome counters.

Manual pause, speed and partial-day progress belong to the snapshot. Temporary dialog suspensions and unconfirmed routes stay with the current interface. Capturing leaves that interface untouched. The host owns document identity, presentation and synchronization metadata. See the [in-memory encoding measurements](simulation.md#performance-baseline).

### Automatic resume and named save points

Each device keeps its own active game in `LinCity/Resume.plist` under Application Support. Losing scene activity, entering the background, closing the game window or quitting on Mac writes a complete snapshot atomically. Opening or creating a city and saving a named revision also refresh the resume file. Startup restores it before advancing the clock or connecting to the library. Time away contributes no simulation time.

The resume file includes the base revision, whether play has changed, the fractional camera position and zoom, map layer, tool, sidebar and log state. It reconstructs a pending route without confirming it. Temporary dialogs and in-flight gestures close on relaunch. An unreadable resume file is set aside for recovery and the event log reports the problem.

**Save City** updates the active save point when the name is unchanged. Entering a different name creates an independent save point. Autosave never publishes a revision. When opening a saved city, compare committed simulation state with the last named save or initial city. This includes paused edits on the same day and excludes navigation and temporary suspensions. If progress exists, offer to save it before opening, cancel the switch, or discard progress. Updating the same point being opened keeps its new revision active. Discarding leaves named history intact. A failed update keeps the current city open.

## W5 · Local saves and iCloud synchronization

When a player saves on one device, the same city must become available automatically on their other devices once synchronization completes. Support both Mac-to-iPad and iPad-to-Mac continuation. Synchronize complete saves at simulation boundaries. Opening a synchronized city resumes from its saved day even if time has passed on another device.

- Commit a complete snapshot to local storage before queuing it for iCloud. Confirm local success immediately after the local commit. If that commit fails, preserve the previous save and exclude the failed revision from synchronization. When offline, allow play and saving of locally available cities. Queue pending changes across app restarts and retry when service returns. Distinguish a successful local save from successful synchronization.
- Give each city a stable identifier and each snapshot a revision linked to its predecessor. A rename preserves identity. Repeated delivery of a revision is harmless. An older revision arriving late cannot roll the city back.
- Validate a downloaded revision before making it available. If another device saves while the city is open, notify the player and protect the active session. Offer to save local progress before switching.
- When two revisions descend independently from a common save, preserve both complete snapshots across restarts. Never choose a winner by timestamp or merge simulation fields. Show the device, in-game date and save time for each. Let the player defer, choose either version to continue or keep both as separate cities.
- Synchronize the resolution through iCloud. When the player chooses one version, keep the other recoverable. When they keep both as separate cities, assign distinct city identities so future progress syncs independently. Redelivery of either original revision must not reopen a resolved conflict.
- Scope synchronization to the player's private account. On sign-out or account change, prevent pending changes from being uploaded to a different account. If sync is unavailable, explain how to resume it and keep local saves usable by their owner.

### Stage 7 storage implementation

The `CityStorage` framework implements [D18](decisions.md) outside the simulation. Version 1 of the `org.lincity.save` envelope uses binary property lists. The [Stage 6 measurements](simulation.md#performance-baseline) showed that they used less than half the bytes of JSON at a higher encoding and decoding cost. CloudKit stores the complete file as a `CKAsset` in the private database. A custom zone and local directory are scoped to the container and user identity. Each `CitySave` record has an immutable UUID record name and a `snapshot` asset field.

Each local commit atomically writes a new UUID-named `.lincity` file. The Pending directory doubles as the durable upload queue. After CloudKit acknowledges a write, the library moves the file to Synced. If acknowledgement was lost, the next attempt verifies the existing remote bytes before marking it synchronized. An incoming transaction must decode, validate and have all its parents available before publication. A malformed file stays in place and the library reports the error.

A saved session carries its base revision. New edits name that base as their parent even if another version arrived during play. Current versions are the revisions with no successors. Choosing between two versions creates a successor with both parents, preserving the unchosen save in history. Keeping both adds a fresh city and revision to the same transaction. Deferring requires no write. The library keeps all revisions, so disk usage and initial validation time grow with history. Measure long histories before introducing any retention policy.

### Host integration

1. Supply one library per account and Application Support directory. Call `CityLibrary.currentAccount(containerID:)` when online. Cache the verified identifier locally for offline reopening with `CityLibrary.open(root:containerID:account:device:)`. Use a recognizable device label. On a first launch without an identity, `CityLibrary.local(root:device:)` provides a device-only library. Never assign those saves automatically to a later sign-in.
2. Opening an account library starts synchronization. Local commits wake it immediately and it checks for remote changes and retries every minute while running. Call `synchronize()` on foreground entry. On an account change, stop the old worker and select the verified account's library. The CloudKit adapter rechecks identity for every transfer.
3. Create a `CitySession` or open a revision. Capture after a complete command or step. Use the returned session from `save(_:)` as the base for subsequent saves. Observe `updates()` for pending, synchronized, local-only and error states. If `alternatives(to:)` reports a new version, offer to save active changes before switching. Loading requires a separate explicit `open(_:)` call.
4. Present current revisions grouped by city. Use `resolve(continuing:other:keepingOtherAs:)` with a new name to keep both, or omit the name to continue one. Use `history(of:)` to reopen an earlier revision. Dates are for display only.

### Device verification

The Mac and iPad host targets share `LinCity.entitlements` and the CloudKit container `iCloud.com.lunarware.LinCity`. The Mac reads the signed entitlement. The iPad reads the matching `LinCityCloudContainer` entry in `AppInfo.plist`. Framework targets do not own the app entitlements.

Use the same CloudKit environment and iCloud account when testing across devices. In Development, confirm a `CitySave` record can be written and read with its `snapshot` Asset field in a private zone. Deploy that schema to Production from CloudKit Console, then test a named save across signed TestFlight builds. Keep existing local-only saves separate and copy them into the account library only on the player’s request.

Run [A28, A38–A42 and A83–A85](acceptance-scenarios.md) on the two devices. Check both transfer directions, sign-out, offline relaunch, a delayed acknowledgement, delivery while playing, both conflict choices and recovery from history. Repeat the pause, trade and map checks A44, A48, A51, A56 and A70. Compare day, map focus and the full validated snapshot at each handoff.

## Historical observations from the source study

The following values document the original game's accounting behavior. They carry no file compatibility requirement.

Both files under `opening/` are gzip-compressed version 98 saves. These are decoded values **before the first step**. Each file has 10,000 cell records, 29 cells with positive population, 17 registered power providers and seven markets.

| File | Saved origin | Day | Treasury | Technology | Sum of cell populations | Pool | Loaded housed average |
|---|---|---:|---:|---:|---:|---:|---:|
| `good_times.scn` | (73, 32) | 803,621 | 32,966,741 | 602,120 | 3,484 | 227 | 766 |
| `bad_times.scn` | (65, 55) | 812,267 | −24,280,960 | 603,313 | 3,461 | 217 | 2,353 |

The loader divides the saved population accumulator by 100 even partway through a month. The accumulators are 76,655 and 235,358 respectively. The displayed average therefore differs from the instantaneous sum. These observations explain the historical population figures.

Evidence — `opening/good_times.scn`, `opening/bad_times.scn`, `ldsvguts.c` function `load_city`, `ldsvgui.c` function `load_opening_city`.
