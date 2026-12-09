# LinCity Rebuilt map and interface requirements

Develop the macOS 27 version first with Swift 6.4. Expect iPadOS 27 to account for most play and design its touch workflows independently. Share rules, simulation state and saves. Choose native controls, layout and input conventions for each platform. Metal renders the main map on both platforms and the minimap on Mac. SwiftUI draws the surrounding controls. See [project goals](AGENTS.md) and [decisions D16–D17](decisions.md).

## Running the iPad app

Select the shared **LinCityPad** scheme and an iPad running iPadOS 27 or the iPad mini simulator. The app supports both portrait and both landscape orientations. The map fills the screen. Both columns of 50-point glass buttons float over it. The upper-right menu can hide or show the construction tools.

The left column starts with Inspect and the square X for Bulldoze. Tap a building category to see unlocked tiles with their names, sizes and costs. Press and slide for a wider icon-only palette. Tap a tile, or press the category and slide to a tile, to select it for repeated placement. Slide to a tile and continue off its right edge to start placing it directly. Touch outside the palette to dismiss it.

| iPad action | Control |
|---|---|
| Inspect | Touch and hold a tile in Inspect. The panel opens beside the touch and closes on release. A quick tap opens trade settings or launch confirmation where available. |
| Live panels | Press Panels in the right column, slide to a panel and release. Slide to the right screen edge to cancel. Drag a title to reposition a panel. Close it with the X. Panels can remain open while playing. |
| Layers | Press Layers, slide to a layer and release. The legend appears at the bottom of the map. Close the legend to keep using the overlay, select the layer again to restore the key, or choose Terrain to remove the overlay. Transit Capacity includes its resource picker in the legend. |
| City Report | Tap the report button, then scroll through lifetime statistics, monthly trends, finances, sustainability and the building census. |
| Playback | Tap Speed or press, slide and release to choose a rate. Slide to the right edge to cancel. The speed multiplier uses Slow as 1×. Pause/Resume is below Speed. The Event Log button is just above the divider. |
| Navigate | Drag with one finger in Inspect. In any mode, drag with two fingers on the map or scroll with two fingers on a trackpad while pointing at the map. Pinch around the midpoint of the two touches. Double-tap to center the touched spot at 1× (30 points per cell). Fit City explicitly centers the entire world. |
| Build | Drag a building out of its group, or select it and drag on the map for repeated placement. The ghost sits above the finger. Release on cyan to build, or drag to any screen edge to cancel. A drop from the picker returns to Inspect. A transport drop returns to Inspect after the route is confirmed or canceled. Taps, canceled gestures and blocked drops spend nothing. |
| Bulldoze | Tap to review a single site and then tap Bulldoze. Drag over a line or rectangle to bulldoze sites that match the starting tile’s type. Every multi-tile drag asks for confirmation and shows the total cost. Single-site fees over 1,000 credits also ask for confirmation. |
| Build transport | Choose whether to replace existing transport beside the preview. Drag the route, review its length, replacements, reused tiles and cost, then confirm the legal portion or cancel. |
| Build a line | Select Power Line or Park, then drag horizontally or vertically. A diagonal drag follows the longer axis. Review the preview and confirm. |
| Play and review | The glass capsule shows date, treasury and population. Hold Event Log to read up to four entries. For longer logs, tap to open the scrollable panel and close it with the circled X. New messages appear beside the button for three seconds or until tapped. |
| Manage cities | Open the ellipsis beside Help for saving, opening, starting a city or fitting the map. |
| Hardware keyboard | The arrow keys pan and 0 fits the city. I selects Inspect, B selects Bulldoze, and Space pauses or resumes. Period (.) returns to Terrain. See Keyboard shortcuts in Help for the layer keys. |

## Running the Mac app

Choose the shared **LinCity** scheme and **My Mac** in Xcode. Press ⌘R. The game starts paused in a random village so you can explore before the first simulation step. Use ⌘N to choose a different village or a bare board. Both start paused.

| Mac action | Control |
|---|---|
| Play or pause | Space, or the bottom pane. Choose a speed there. |
| Pan and zoom | Scroll, drag in Inspect, or use the arrow keys when the map has keyboard focus. Pinch around the pointer or use the zoom controls in the View menu. Home and ⌘0 fit the whole city. |
| Overlays and mini-map | Choose a layer in View → Overlay. Period (.) returns to Terrain, H shows Housing Occupancy, and ⌘M toggles the mini-map. |
| Inspect and build | Click the Inspect arrow above the building search field or press I. Hold the mouse button on a tile to inspect it. Release to close the panel. A quick click opens trade settings or launch confirmation where available. Drag a building from the sidebar to place it once. Leaving the game window cancels the drag immediately, even if the pointer re-enters before release. Releasing a building drag returns to Inspect whether placement succeeds or fails. For tracks, roads, rail, power lines and parks, confirm or cancel the route to return to Inspect. Click a building in the sidebar to select it for repeated placement. The translucent sprite snaps to the map with its top-left cell under the pointer. Cyan marks a legal footprint and red marks a blocked one. Dropping outside the map or on a blocked site costs nothing. Dragging with another building selected pans the map. |
| Duplicate a building | Option-click an existing building, then click a destination. You can also hold Option and drag directly from the building. Transport copies use the same confirmation as sidebar drops. |
| Transport | Drag a route. The longer axis runs first. A clear route commits on release. A blocked route waits for confirmation, a replacement drag or cancellation. |
| Power lines and parks | Drag a straight row or column. A diagonal drag follows the longer axis. A clear line commits on release, and a blocked line waits for confirmation. |
| Demolish | B selects Bulldoze. Click a single site or drag over a line or rectangle to bulldoze sites that match the starting tile’s type. Every multi-tile drag asks for confirmation and shows the total cost. Single-site fees over 1,000 credits also ask for confirmation. |
| Cancel | Escape returns to Inspect. Cancel on a route discards the quote. |
| Sidebars and reports | ⌥⌘L and ⌥⌘R toggle construction and inspection separately. ⌘R opens City Report in a separate window. It takes a snapshot when opened and refreshes at the beginning of each simulated month or when another city is loaded. The header shows the snapshot date. Use Refresh to update the report immediately, including while paused. |
| Save and open | ⌘S saves the current city. ⌘O lists saved cities and earlier versions. Save before quitting. |
| Help | ⌘/ opens gameplay help. |

### Metal rendering on Mac

The LinCity scheme requires the Metal toolchain to compile `Map.metal` into the app’s default shader library. The app uses a Metal device at runtime. AppKit handles mouse and trackpad events on the main `MTKView`. The overview uses a second `MTKView`. Both draw on demand and share the same pipeline, sprite atlas and city data.

Each 16-byte cell record locates its 16×16 region of the source artwork, including the correct portion of a multi-cell building. It also carries the layer tint, route state and overview color. The renderer refreshes the cell buffer when the session or layer changes. Each view draws a single triangle over its surface. The shader maps each pixel back to the world using the same viewport as pointer input and applies the overlay, grid, selection and previews. Camera and hover changes reuse the existing buffer. The GPU never advances the simulation or requests power.

The atlas has four resolutions at 16, 8, 4 and 2 texels per map cell. The renderer averages each sprite in linear light while building the lower resolutions. Grass and fully connected water wrap their padding so the filter samples across matching terrain cells. Other sprites extend their edge pixels to prevent color bleeding between atlas slots. The shader uses the size of a cell in drawable pixels, including Retina scale. It reads exact source pixels at close zoom and blends between atlas levels as the map shrinks. Placement previews use the same filtering.

The Mac window starts an update roughly every 33 ms and allows only one update in flight. The simulation advances a copy of the displayed city off the main actor. SwiftUI and Metal continue to use the last complete state. Inspection and camera movement can proceed while the simulation runs. Commands apply to the displayed day. If a command edits the session, the player pauses or loads a city, or the window becomes inactive, the app discards the pending result and its events. A discarded batch can slow play during repeated edits.

The app limits each update to 150 ms of active time to keep delayed frames from causing unbounded work. Time spent computing an update counts toward the 33 ms interval. On slow hardware or dense cities, Fast can run below its target rate.

Add bundled artwork to [DefaultTiles](../LinCityShared/DefaultTiles). The [tile-set contract](../LinCityShared/TileSet.swift) lists the required filenames and pixel dimensions for the map and construction icons. A missing, unreadable, or incorrectly sized PNG reports a load error. The loader decodes the PNGs once and the renderer uploads them to one Metal atlas.

Draw replacement tiles from overhead. Use rooflines and footprints to show building shape. A narrow strip of wall can help show the height of apartment blocks and towers. Give later civic buildings more of the tile, with smaller lawns and compact paved approaches.

Both apps ship with the bundled `DefaultTiles` folder. Use **Tile Set** in the iPad ellipsis menu or the Mac **City** menu to change artwork. The **Development** choice is available in Debug builds. Place its overrides in [DevelopmentTiles](../LinCityShared/DevelopmentTiles). Missing overrides use the corresponding PNG in `DefaultTiles`.

Choose **Classic** to download the original artwork on first use. The app validates the full tile set before installing it in Application Support. Installed Classic tiles work offline. The app remembers the selected tile set on the device and switches to Default if it cannot load or install the selected set.

To regenerate the optional Classic artwork archive, run this from the repository root. The converter uses Python’s standard library and accepts `-o` to set a different output path.

```sh
python3 resources/generate_classic_tiles.py resources/lincity-1.12.0.tar.gz
```

The default output is the ignored `resources/Classic.tar`. Its `Classic/` directory contains the map and building PNGs, the upstream copyright and GPL notices, and the converter. The unchanged sprite data, palette, tile-name header, and notices are under `Classic/source/lincity-1.12.0/`. The original interface icons are excluded.

To regenerate the archive using only the contents of the download, unpack it and run:

```sh
python3 Classic/generate_classic_tiles.py Classic/source/lincity-1.12.0 -o Classic.tar
```

### Map appearance and animation

The map selects artwork from the committed simulation state. Calendar-driven changes follow city days. Sequences timed in milliseconds use elapsed active play time, including partial days. They freeze during manual pause, blocking dialogs and other clock suspensions. New saves preserve animation timing. Older saves start with a fresh artwork clock and keep their existing production, season and inventory state. Construction icons and placement previews keep a representative frame.

| Map element | Appearance in the Swift app |
| --- | --- |
| Farms | `farm0` when the previous year's staffed food deliveries numbered 200 or fewer. Productive farms play `farm1` through `farm16` in a four-year rotation, one frame every 300 city days. Each crop year shows sowing, shoots, ripe crops and harvest. Position staggers the loop across farms. |
| Light industry | Previous month's output as a percentage of capacity selects high above 80%, medium above 55%, low above 25%, or quiet above zero. Each active band cycles through four images every 290 ms. Zero output holds `industrylq1`, the original idle image. |
| Heavy industry | Previous month's output selects high above 80%, medium above 30%, or low above zero. Each active band cycles through eight images every 290 ms. Zero output holds `industryhc`. |
| Market | Empty when it has neither food nor jobs. Low below 10% of food capacity, medium below 75%, and full from 75% up. |
| Coal mine and coal plant | Full above 80,000 stored coal and medium above 50,000. Below that, low means any coal at a mine or more than 10,000 at a plant. The remaining state is empty. |
| Ore mine | Remaining ore across the footprint selects `oremine1` through `oremine8`, from full to depleted. The original reserve bands use `floor(7 × (reserve + 1,500) / 16,000)`, capped at 7 and subtracted from 8. |
| Commune | Cycles through frames 1–6 or 8–13 every 750 ms. On day 48 of each month, the alternate cycle is selected if the commune shipped steel on day 40 and moves coal, ore or waste on day 48. Both loops show a smoking charcoal mound. Frames 8–13 also show the steel-production campfire. |
| Blacksmith, mill and pottery | Blacksmith and mill loop frames 1–6 at 200 and 300 ms, with frame 0 at placement or reset. Pottery maintains a ten-stage clock at 280 ms. A full goods store shows clear kilns (frame 1). While working, frames 6–10 show lower kiln smoke if all 100 days last month produced goods. Otherwise frames 2–5 show upper kiln smoke. Pottery uses frame 0 at placement and throughout a supply closure. The simulation applies pollution at the cycle boundary. |
| Windmill | Three sail frames advance while generating and hold when workers are unavailable. Local windmills use the white sails at 160 ms per frame. Modern windmills use the grid's red, red/green or green indicator at 120 ms per frame. |
| Substation and power lines | The substation uses red for deficit, red/green for marginal and green for adequate power. Line shape follows connections, including crossings over a single transport or water tile and excluding local windmills. A marginal or adequate grid briefly shows a bright line sprite once every 25 city days. Position staggers the pulse instead of the original traversal order. Deficit lines use the dark sprite. |
| Fire station and cricket pitch | Successful coverage refresh starts one sequence. Fire station frames 1–10 run at 250 ms with 10 extra ticks at frame 7. Cricket frames 1–7 run at 750 ms. Each returns to frame 1. A refresh during a running sequence leaves that sequence in progress. |
| Fire and burnt cells | Active fire cycles through five frames at 350 ms. Recovery uses `firedone1` through `firedone4` in successive 3,000-day bands before grass returns. |
| Monument | Construction art changes at 17,500, 140,000, 210,000, 280,000 and 350,000 jobs. The completed monument is static. |
| Rocket pad | Shows construction frames 1–4, with transitions at 25%, 60% and 90%. At 100%, it loops frames 5–7 every 450 ms until launch, then shows `rocketflown`. |
| Landfill, transport and water | A landfill advances through `tip0` to `tip8` in 1,250,000-waste bands. Track, road, rail and water choose their shape from cardinal connections. |

The original checked market graphics every 25 days and ore-mine graphics every 128 days. Swift reads their current values when rebuilding map cells. Timed loops such as active fire, industry and a ready rocket use the shared artwork clock instead of separate legacy renderer deadlines. Original map PNGs with no selector in the current game remain in the original set for reference. These include the import-port and lake-park drawings and spare construction poses.

Reference in the bundled 1.12.0 source archive. See `engine.c` for crops, industry, mines, communes, workshops, services, fires, monuments, rockets and landfills, `market.c` for food bands, `power.c` for grid indicators and line pulses, and `lin-city.h` for animation intervals.

The signed app checks for a CloudKit capability and uses the first configured iCloud container. Without one, it uses the local library in the app sandbox and labels saves **On this Mac**. Local-only saves remain separate from later account libraries. See [storage and account handling](world-and-persistence.md#host-integration).

## Live panels

Resources shows the current total population (including unhoused people), technology, stocks in all markets including waste, and treasury. Cargo on transport and inventories inside workshops are excluded. Each bar compares today’s value with the previous month-end. Green grows to the right for an increase and red to the left for a decrease. The length represents the change divided by the larger absolute value, capped at the full half-bar. The first month and older saves without exact month-end readings show neutral bars until a baseline is available. The City Report charts monthly market averages, including waste.

People uses live population counts, the percentage housed, the number of shanty settlements and cumulative evacuations. Unemployment and hunger use the last completed month’s affected resident-days divided by housed resident-days. Deaths here include only starvation and pollution during that month. A dash indicates missing data or a percentage without a denominator.

Finance shows the current treasury and the last completed year’s income and expenses. City Report includes the complete breakdown and net income for that year. Operating Costs itemizes the annual operating subtotal shown in Finance, including interest. Annual amounts appear after the first year closes.

Economy plots up to ten years of monthly population, unhoused, unemployment and starvation counts on a shared square-root scale. Sustainability shows progress toward all six goals.

The session remembers open panels and iPad positions. Panel changes do not pause the simulation.

## LinCity Rebuilt Help and the Building Atlas

The question mark on the right opens Help directly from the Mac toolbar or iPad header beside the ellipsis. On Mac, Help and Building Atlas share one resizable window. The city keeps running while you read. On iPad, Help stays in the current display and pauses play. Trade settings keep their own pause on both platforms.

Open Help for an introduction, city concepts, networks, materials, goals and the building catalog. The Building Atlas shortcut opens the same guide at Housing. On iPad, find this shortcut inside Help. Help inside Trade settings opens Market controls or Port and returns to the trade dialog when closed. Back retraces visits. Prev and Next follow the contents across section boundaries. See also buttons preserve the topic links in the original player help and add links between related entries.

Illustrated examples use the selected tile set. They reconstruct the site arrangements in the original help, with spacing adjusted to show the current nine-cell trading limit. The examples are illustrations and do not change the city.

The guide describes the Swift rules in new wording. **Deviations from The Original** summarizes the [decision log](decisions.md) for players. The former import and export pages share Port, and the old mini screen links lead to Reading the map. Missing legacy targets for power and coal power lead to Electricity and Coal plant. Obsolete interface screens and navigation buttons are omitted.

The shared Mac and iPad atlas pairs each site diagram and fact sheet with operating notes covering placement, supply, signs of activity and common problems. Housing cards compare base birth rates and natural death rates as Low, Moderate or High. Compare natural deaths at each type’s own crowding threshold with food and clean air. The Housing Occupancy diagnostic retains the live numerical birth roll.

## Main window and native controls

On Mac, the map fills the main window. Give the player independent control over a left sidebar and a right sidebar. Hiding either returns its space to the map. Keep a separate pane centered along the bottom of the window for Pause/Resume, play speed and the event log. These remain available with either or both sidebars hidden.

| Area | Proposed arrangement on Mac |
|---|---|
| Left sidebar | Construction picker, demolition and transport tools. Use recognizable building icons in native controls with readable names, selection state and availability. |
| Right sidebar | Layer menu, then City Report and Survey Coal on one row. The mini-map and live panels each have a disclosure control. The scrollbar keeps its gutter when every section fits. Tile details open on the map while inspecting. |
| Bottom-center pane | Keep time controls beside the latest event. Let the player expand the log to review earlier entries and navigate to incidents with a map location. |

Keep the current map focus, zoom and active overlay when showing or hiding a sidebar. Make both sidebars easy to reopen. Keep the date, treasury and population visible during ordinary play even with both sidebars hidden. Interacting with a pane must never issue a command to the map beneath it.

The original screenshots show a building palette on the left and city information on the right while the same district switches between terrain and pollution views. [Original LinCity screenshot gallery](https://lincity.sourceforge.net/screenshots/index.html)

### Platform priorities

- **Mac.** Take advantage of resizable windows, native sidebar and inspector controls, menus, keyboard shortcuts and precise pointer previews. Keep frequently used tools accessible while the player works on the map.
- **iPad.** Optimize repeated building, inspection and navigation for direct touch. Float the tools and inspectors over the map and keep the bottom pane clear of system gestures. Keep building icons visible and make the full workflow accessible without a keyboard or pointer.
- **Both.** Use the appropriate native picker, button or list for each platform. Each building choice must include its building icon and an accessible name. Evaluate each interface by how well players can complete the same game actions. The control arrangement and gesture sequence may differ.

## U1 · Navigate and select

Provide continuous pan and zoom between a whole-city overview and a view where individual cells can be selected. Keep the world point beneath a zoom gesture stable unless constrained by a map edge. Place the inspection panel beside the tile where space permits. Preserve map focus through window resizing and iPad rotation. Let the player jump to a location from an overview showing the current viewport.

| Intent | Mac proposal | iPad proposal |
|---|---|---|
| Move around | Trackpad scroll or drag in navigation mode | One-finger drag in Inspect, two-finger drag or trackpad scroll in any mode |
| Change scale | Pinch or use visible zoom controls | Pinch or use visible zoom controls. Double-tap to center at 1×. |
| Inspect | Hold the mouse button on a cell | Touch and hold a cell |
| Build | Hover for preview, click to commit | Drag and release at a legal site above the fingertip |
| Lay transport | Drag to preview. Release commits a clear route. Confirm a partial route separately. | Drag the route and confirm the preview |
| Cancel | Escape or visible cancel action | Visible cancel action |

On iPad, handle both direct touches and [indirect trackpad gestures](https://developer.apple.com/documentation/bundleresources/information-property-list/uiapplicationsupportsindirectinputevents). For trackpad input, pan by the horizontal and vertical scroll deltas at the current scale. For pinch, use the pointer as the anchor and apply the cumulative magnification to the starting scale. Test a Mac trackpad pinch over the simulated map separately from simulated fingers. For direct input, derive pan and zoom together from the original pair of touches. Preserve the world point under their midpoint when zooming out to the minimum scale and back. Permit margins at the edges so ordinary zooming never forces the camera to the middle of the world. Adding a second finger cancels construction. Lifting one finger after a pinch cannot place a building.

Use one world-to-screen mapping for terrain, overlays, preview, selection and hit testing. A gesture that becomes a pan or pinch cancels pending placement. Ignore input outside the world. Preserve the [W1](world-and-persistence.md) border policy at every zoom level. No action may require hover, a secondary mouse button or a physical keyboard on iPad.

Evidence — `geometry.c` function `adjust_main_origin`, `mouse.c` map and multitransport handling, `screen.c` functions `draw_mini_screen`, `draw_mini_screen_cursor`, `help/mini-screen.hlp`.

## U2 · Construct and demolish

1. Expose all [B1](buildings-and-resources.md) tools, including the six residential choices. Show the current price, size, availability and prerequisites. Tell the player when a tool becomes available. Provide contextual help for what a building needs, produces and connects to.
2. Preview the exact footprint and price. Explain blocked cells, world limits, debt restrictions, registry limits, missing river access, prior landfill or insufficient ore. Revalidate at commit if the city has changed. A revised price or route requires a refreshed preview.
3. Show transport length, reused cells, replacements and total cost. Require an explicit overwrite setting to replace a different transport type. If blocked, highlight the continuous section from the start up to the first obstruction. Mark the obstruction and explain why construction stops. Exclude the obstruction and everything beyond it from the length and price. On both platforms, releasing a blocked drag leaves the preview open. Let the player confirm the highlighted section, adjust the route or cancel. Disable confirmation when no segment can be built. If revalidation changes the route or price, show the revision and request fresh confirmation.
4. Give demolition a distinct mode, highlight the whole owner and show its fee. Warn about expensive removal and fire risks. Explain protected tips. A canceled confirmation leaves city and treasury intact.

Evidence — `module_buttons.c` functions `update_avail_modules`, `draw_selected_module_cost`, `mouse.c` functions `choose_residence`, `mt_draw`, `mt_perm`, `check_bulldoze_area`, `engine.c` function `place_item`.

## U3 · Inspect and act

Show the touched cell’s terrain and environmental data alongside the details of its owning building. Keep the panel updated while held. Open available actions with a quick tap or click on the building. Include applicable values from the following groups.

- Homes show residents, food, employment, electricity, pollution and service coverage. Transport and markets show each resource and capacity. Producers show inputs, remaining reserves, storage, output and recent activity. Power facilities show generation, delivery and grid condition.
- Show one **Exchange with transport** toggle per market resource for food, jobs, coal, goods, ore and steel. All six start on. Explain that waste moves automatically and nearby buildings still trade directly. At ports, show independent **Import** and **Export** controls and totals for food, coal, goods, ore and steel. Both directions start off. See [B3](buildings-and-resources.md) and the [decision log](decisions.md).
- Show construction progress at monuments and rocket pads. Ask before launching a ready rocket. Present success, failure and fires. For evacuation flights show the actual passenger count, cumulative evacuations and the [S7](simulation.md) completion message when everyone has left. Allow a player to locate an incident from its notification.
- Make new game, both start modes, save, load, preferences, statistics and help reachable on each platform. Describe the cause of a failed load and keep the current city accessible.

Evidence — `mps.c` function `mappoint_stats` and group inspectors, `mouse.c` function `do_market_cb_template` and launch handling, `lchelp.c` menu actions, `ldsvgui.c`, `help/infowin.hlp`.

## U4 · Map overlays

Provide a named layer selector, a return to normal terrain and a legend showing units or category meanings. Keep overlays aligned during zoom, pan and resize. Use symbols or text alongside color for important distinctions. Inspection must work while a layer is active.

| Layer | Information required |
|---|---|
| Normal | Land, water, structures, transport and power connections, construction and incident states |
| Pollution | Per-cell intensity. Preserve the low band below 4, intermediate values through 599 and high band from 600. |
| Unemployment | Cover each residence footprint using its employment counter. Bands are below −20, −20 through 9, and 10 or higher. |
| Starvation | Show homes with no recorded starvation as healthy from the day they are built. For a recorded day, including day zero, show recent starvation for ages 0–19 days, recovering for 20–99 days and healthy from 100 days onward. |
| Power | Distinguish availability for industrial requests, local-only supply and unavailable power. |
| Fire, health and cricket | Three separate layers showing current effective coverage, including gaps from inadequate supplies. |
| Coal | Survey Coal in the Mac sidebar or iPad city menu asks for confirmation of the 1,000,000-credit fee. The Coal layer unlocks after surveying and distinguishes zero, 1–4,999 and at least 5,000. Opening the layer again is free. |
| Transit Capacity | Choose any commodity and show how much of each track, road, or rail tile's capacity it uses. Use gray for empty, green below 75%, amber from 75% to below full, and red at capacity. |

**Power overlay.** Show the daily electricity cost in the layer selector or legend while active. The simulation charges once per active day under [B4](buildings-and-resources.md), even when both map views show power. Read availability from the current simulation state. All layer refreshes are read-only. The coal survey is a separate player command.

Evidence — `screen.c` family `draw_mini_screen_*`, `power.c` function `get_power`, `engine.c` function `do_coal_survey`.

## U5 · Time and citywide feedback

Keep date, current speed, pause state, treasury and population visible during ordinary map use. Provide pause, slow, medium and fast. Pause toggles back to the previous speed. Selecting a speed resumes play. Slow, Medium and Fast default to 60, 20 and 1 seconds per game year respectively. Both apps show the speed multiplier relative to Slow. Existing saved speed overrides are reflected in the labels.

**True pause.** Keep the paused indicator visible and allow the player to build, bulldoze, inspect, pan and zoom. Show the immediate effects of each confirmed edit, including costs and displaced residents. Keep the simulation stopped until the player selects Resume or a speed. Resume restores the previous speed. See [S1](simulation.md) for clock behavior.

**City news.** Fires, rocket readiness and flight results, completed evacuations, sustainability and first technology milestones pause play for acknowledgment. Events from one update share a centered panel. OK dismisses it and Show on Map also centers the first reported location. The log keeps a copy. Autosave preserves outstanding messages. Opening a named save rebuilds the log without replaying historical announcements.

LinCity 1.12 defaulted to an OK dialog. Its optional popup suppression redirected messages to the status area (see `cliglobs.c` and `screen.c`, `display_info_message`).

**Temporary pause.** Show that time is stopped throughout blocking dialogs, market and port trade configuration, and route planning from the first preview through adjustment, confirmation or cancellation. Keep the city paused while any of these activities remains open. Apply confirmed changes before resuming. On closing the last activity, return to the previous speed or remain manually paused if the player had paused the game. Elapsed time during the interruption adds no simulation steps or gameplay timer progress.

Show trends for population, technology, food, jobs, treasury, coal, goods, ore and steel. Keep monthly population, unhoused pool, hunger and unemployment history. Show last year's revenue and expenses with an operating-cost breakdown, deaths and evacuations, and progress toward each of the six [S7](simulation.md) goals. Explain resets and distinguish a monthly average from a current count. Changing the chart or layout must never advance history.

Evidence — `main.c` loop around `do_time_step`, `timer.c` speed selectors, `lin-city.h` timing constants, `pbar.h` indicators, `mps.c` global reports, `screen.c` functions `do_history_linegraph`, `do_sust_barchart`, `stats.c` function `add_daily_to_monthly`. See [acceptance scenarios](acceptance-scenarios.md).

## U6 · Saved cities across devices

Open the same saved city from Mac or iPad through the saved-games list. Show its name, in-game date and last save time. Distinguish a local save awaiting sync, a synchronized revision and a sync failure. A local save confirmation must accurately describe where progress is available.

Keep locally saved cities playable offline. Show whether the latest local save is waiting for iCloud, synced or needs attention. When a newer revision arrives during play, protect the open session and let the player decide when to switch.

For a conflict, show both versions with their device, in-game date and save time. Let the player continue either version, keep both as separate cities or decide later. Explain how to recover the other version after choosing one. See [W4–W5](world-and-persistence.md).
