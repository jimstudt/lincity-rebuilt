# Acceptance scenarios

These are specifications for future verification. Expected results follow the source study and project decisions. Proposed behavior is identified in the cases or their section introductions. No Swift game or live C session was used to obtain them.

| Prefix | Requirements and underlying source references |
|---|---|
| S | [Simulation](simulation.md) |
| B | [Construction and resources](buildings-and-resources.md) |
| W | [World and persistence](world-and-persistence.md) |
| U | [Map and interface](map-and-interface.md) |

For isolated checks use a fresh interior site, zero unrelated counters, no competing providers, unlocked tools and sufficient credit unless specified. “Step” means one full day. “Invoke” means evaluate only the named operation at the stated point so that another tile cannot consume the observation. Supply fixed random outcomes where indicated. Record day, command, visit order, draws and the first differing field on failure.

## Calendar, population and accounts

| Case | Starting state and action | Expected result |
|---|---|---|
| A01 · S1, S4 | Start a bare city, advance 98 days, then step twice. | Day 98 has technology 0. Day 99 closes the month with technology 2. Day 100 starts the next month with one daily sample and technology 2. |
| A02 · S1, S5 | On day 1,198 use an empty world, zero cash, an income base of 1,000 and transport cost of 100. Step twice at default rates. | Day 1,199 credits 80 and charges 14, leaving 66. Day 1,200 resets current accounts and retains 80 and 14 in last year's report. |
| A03 · S5 | Invoke annual close at −2,999 with a 1,000 income base and all other bases zero. | Income adds 80. Interest on −2,919 costs 30. Final balance is −2,949. |
| A04 · S3 | Invoke month close with a population sum of 12,399, a pool of 101, a previous peak of 0 and pool draw 100. | Housed average 123, peak 224, then pool 91. |
| A05 · S3 | An occupied fed home has no food source. Invoke two residence updates without births, deaths or migration. | The first clears fed status. The second records starvation at the current day and counts the residents as starving. |
| A06 · S4 | Invoke month close separately with zero population and technology 11,000 and 11,001. | The first becomes 11,002. The second becomes 10,978 after truncating the remaining balance. |
| A07 · S4 | Start a year with three schools and two universities. Invoke a stocked university on days with remainders 30 and 31. | Intake is 30. The first update awards four technology points and the second zero. Both consume the research inputs. |
| A08 · S6 | Invoke a park at pollution 11 on day 2, then at 10 on day 4. Attempt ignition of a covered market with draw 0. | Pollution falls to 10 and stays there. The market survives. |
| A09 · S7 | With a baseline of 6,000, assess 6,150 and 6,151 separately. | The first advances the population streak. The second zeros it and changes the baseline to 6,151. |
| A10 · S7 | Set streaks in table order to 180, 180, 60, 60, 120 and 57. Pass a three-year fire check, then refresh the chart twice. | Fire reaches 60 and the city qualifies. Announce once. A later failed fire check clears the streak and eligibility. |
| A11 · S7 | Five consecutive successes, a ready pad, 1,200 in the pool, empty houses. Confirm launch with both draws zero. Repeat separately with technology 800,000 and first draw 900,000. | Success leaves 200 in the pool and adds 1,000 evacuations. Failure resets the streak and triggers the incident path. Both attempts mark their pad flown. |

## Construction and supply

| Case | Starting state and action | Expected result |
|---|---|---|
| A12 · B1 | Recheck road availability at 49,999, 50,000, 45,000 and 44,999 in that order, initially locked. | Locked, available, still available, locked. At 50,000 the price is 225. |
| A13 · B2, W1 | At technology 0 and balance 0 build a market at (20, 20). Try an overlapping second market. | Four occupied cells, one registration, 2,000 jobs, balance −100. The second attempt adds no charge or registration. |
| A14 · B2 | With technology 2,000 try a park at −1 and at 0 in separate trials. | Reject the first. Accept the second and charge 1,050. |
| A15 · B2 | Demolish an ML home with 37 people via its lower-right cell. Begin with pool 10, treasury 2,000 and local pollution 31. | Pool 47, treasury 1,000, nine cleared cells. Pollution and reserves survive. |
| A16 · B2 | At (20, 20) try a port with ordinary water at (24, 20) and river water at (24, 21–23). Then connect the first cell to the river and retry. | First attempt fails without charge. The second succeeds with four river flags. |
| A17 · B2, U2 | On clear, unflagged land set the entire 4×4 reserve to 999 units combined. Try a mine, then add one unit at the bottom-right corner and retry. | Preview and placement both reject 999 without charge and accept exactly 1,000. The last corner counts toward the total. |
| A18 · B2 | Fill the provider registry to 512 entries. Try adding a windmill and then a market with an empty market registry. | The windmill fails without cost. The market succeeds independently. |
| A19 · B3 | Request ten food from a single market at offset (9, 9) with stocks 10 and 11 in separate runs. Repeat with 11 at (10, 0). | Exact stock fails and remains 10. Stock 11 succeeds and leaves 1. Offset ten fails. |
| A20 · B3 | Request ten jobs from a market with 15 and then 16 jobs in separate trials. Obtain ten goods from stock 11. | Only 16 jobs suffices, leaving 6 and adding 10 taxable jobs. Goods leave 1, add 10 to goods tax base and usage, and generate 3 waste. |
| A21 · B3 | A 2×2 consumer has no market and two edge tracks holding 4 and 5 food. Request 10, then 9. | First request fails with stocks intact. Second succeeds and empties both tracks. |
| A22 · B3 | Invoke one track update with 7 food locally and 2 on its sole connected neighbor. | Local food becomes 5 and the neighbor holds 4. Total remains 9. |
| A23 · B4 | A grid has 100 generated units, 3 lines and prior demand 80. Settle, then request 98 and 97 from its sole nearby substation. | Supply 97, margin 17, marginal status. The first request fails without debit. The second uses all 97. Demand totals 195 and local delivery 97. |
| A24 · B5 | Invoke separate fully staffed farms built at technology 500,000 with ample storage, once powered and once unpowered. | Food delivered is 825 and 137 respectively. Changing current city technology alone leaves the stored bonus at 275. |
| A25 · B5 | Invoke fire coverage at (40, 40) with 1,800 jobs and 600 goods. Repeat after clearing coverage with one fewer job. | Exact stocks are consumed. Both axes cover 22 through 57. Coordinate 58 is outside. The short trial supplies no coverage and consumes neither input. |
| A26 · B5, S7 | A non-full tip has 29 waste on its west track. Invoke once. Repeat separately with zero waste on a connected track. | First trial stores 2 and leaves 9. Both interrupt the legacy extraction and landfill streak. |
| A99 · B5, D29 | Run an unpowered farm with ample food storage and zero, one, four or fourteen jobs available to hire. | The farm delivers 30, 47, 64 or 137 food, respectively. |

## World and saved games

| Case | Starting state and action | Expected result |
|---|---|---|
| A27 · W1–W2 | Create each new-game mode and inspect before stepping. | Each has 10,000 cells, ore 1,000 per cell, an unsurveyed map, zero treasury and 100 in the pool. The village adds 100 housed residents and the two distinct market inventories in W2. |
| A28 · W3–W5, U6 | Save a named city on Mac with a partly built monument and a completed coal survey. After sync, open it on iPad, advance one day, save and reopen on Mac after sync. | Both transfers happen automatically. The same city retains construction progress and survey status. Mac resumes on the new day with the iPad revision. |
| A29 · W3, S2 | Save just before year close with pending generation, partial construction, trade flags and a survey. Continue two days. Reload and repeat the same commands. | City state, next random outcomes, inventories, bills and streaks match uninterrupted play. Restoring in a different window changes only presentation. |
| A30 · W3 | Load truncated data and a city with an orphaned continuation cell. Simulate a failed replacement save. | Explain each failure. Keep the current city usable and the previous save readable. |

## Mac and iPad workflows

Verify Mac workflows first. When the iPad interface is available, exercise the same gameplay goals using its own native interactions. Compare world coordinates and state at the same simulation day. See [U1](map-and-interface.md).

| Case | Starting state and action | Expected result |
|---|---|---|
| A31 · U1–U2 | Focus on the corner of a 4×4 farm. Zoom, pan, resize or rotate, then select each corner. Start a placement and change to a pan. On iPad pinch out to the limit and back off center, then double-tap a different spot. | The pinch returns to the original focus. Double-tap centers the second spot at 1×. All corners select one farm. Overlay and preview stay aligned. Navigation commits no placement. |
| A32 · U2 | Preview three track cells at zero technology, one already track and two empty. Cancel, repeat and commit. | Preview costs 2. Cancel changes nothing. Commit charges 2 and creates two cells. |
| A33 · U3–U4 | Pause with 25 power units remaining. Inspect buildings and repeatedly switch all layers, including power. | Day, supply, demand, money, histories and random stream remain fixed. |
| A34 · U4 | Open coal before surveying, cancel, confirm once and reopen. Inspect reserves 0, 4,999 and 5,000. | Reveal only after confirmation. Charge exactly 1,000,000 once. Show three distinct bands. |
| A35 · U4 | Compare residences at starvation ages 19, 20, 99 and 100 and employment counters −21, −20, 9 and 10. | Each sequence shows the first, middle, middle and final bands over the full home footprint. |
| A36 · U5 | Pause from medium, save, place a farm, resize and resume. Repeat a controlled sequence at each speed for 100 steps. | Explicit building changes occur while paused with no day advance. Resume at medium. With identical inputs, draws and gameplay timer events, city results agree at step 100. |

## Save format and synchronization

A37 checks the format decision. A38–A42 exercise the iCloud safeguards in [W4–W5](world-and-persistence.md) and [U6](map-and-interface.md).

| Case | Starting state and action | Expected result |
|---|---|---|
| A37 · W4 | Inspect available open and save formats on each platform. Place an original LinCity file alongside a native save. | Only native saves are eligible to open or write. The original file stays untouched and never enters the sync queue. |
| A38 · W5, U6 | Disconnect iPad, advance a downloaded city, save and restart offline. Reconnect and deliver the pending revision twice. | The save survives restart and shows as pending until synced. Mac receives one updated city. |
| A39 · W5, U6 | Starting from one revision, build a farm offline on Mac and a market at the same site offline on iPad. Save both and reconnect. | Both revisions remain recoverable. The player can distinguish them and keep both. Each has its own correct building and treasury. |
| A40 · W5, U6 | With a city open on Mac, save a newer revision on iPad. Deliver it, then redeliver its predecessor. | Mac offers the new version while protecting the active session. The delayed predecessor cannot roll back the latest save. |
| A41 · W4–W5 | Deliver a truncated revision and separately a revision from an unsupported future schema. | Keep the last valid local save usable, explain each failure and preserve the newer remote data. |
| A42 · W5 | Queue an offline save under one account, then switch accounts before reconnecting. | The second account receives no city or queued upload from the first. |

## Power overlay consumption

| Case | Starting state and action | Expected result |
|---|---|---|
| A43 · S1, B4, U4 | Run identical cities for ten days with ample power. Keep the layer off in one, on in the overview in another and on in both views in a third. Vary frame rate, zoom, window size and speed. | The first has zero overlay demand. Each other run records ten identical daily charges. Building requests remain separate. |
| A44 · S1, B4, W3 | Toggle on and off between steps. Step once, enable power, save while paused and restore on another device. Resume for one day, then disable before the next step. | Only the first day after resuming incurs the overlay charge. Saving, loading and drawing the restored view consume nothing. |
| A45 · B4 | **Proposed rate.** Start the overlay phase with two grids holding 25 and 0 units and zero demand. Apply the active overlay charge. | Each records one unit of demand. Remaining supplies are 24 and 0. The supplied grid covers only its own charge. |

## True pause

| Case | Starting state and action | Expected result |
|---|---|---|
| A46 · S1, B2, U5 | Pause at day 98 with technology 0 and 2,000 cash. Build a market, inspect it through a secondary cell, then bulldoze it. | The inspector shows 2,000 starting jobs and the treasury shows 1,900. Demolition clears all four cells, unregisters the market and leaves 1,800. Day stays 98 throughout. |
| A47 · S1, S6, U5 | Pause at day 98 with five seconds left on a fire’s spread grace period. Wait a minute, inspect the fire and dismiss help. Resume at the previous speed. | Day and fire counters stay fixed while paused. The first resumed step closes day 99 exactly once. Spread remains ineligible until five more seconds of active play elapse. |
| A48 · S1, W3, U5 | Pause from slow speed, bulldoze an occupied home and save. Open the synced city on the other device. | The home is gone, the pool includes its displaced residents and the fee was charged once. The city remains paused on the saved day until Resume restores slow speed. |

## Mine and landfill footprints

| Case | Starting state and action | Expected result |
|---|---|---|
| A49 · B2, W1 | On previously mined, clear land with 400 ore units in total, record each cell’s reserve. Preview and cancel a tip, then build it and let it degrade to grass. | Cancel leaves every flag clear. Building marks all 16 cells and no neighbors. The same 16 flags remain after degradation. Each reserve matches its original value throughout. |
| A50 · B2, U2 | On an otherwise eligible 4×4 site, flag just one cell as former landfill. Repeat for each of the 16 positions with both an ore mine and a tip. Then move the flag just outside the site. | Every overlap blocks preview and construction with a landfill explanation. No failed attempt costs money or marks extra cells. Both tools permit the adjacent site in separate trials. |
| A51 · W1, W3, W5 | Build and bulldoze a track on a former landfill after it returns to grass. Save on Mac, sync and open on iPad. | The track cell and all 15 other former landfill cells retain their flags and ore values. Mines and tips remain barred on any overlap. |

## Market exchange and port controls

For A52–A54 evaluate one exchange with adjacent rail per trial, with no competing transfers. Repeat the inspector checks on Mac and iPad.

| Case | Starting state and action | Expected result |
|---|---|---|
| A52 · B3 | Enable **Exchange with transport** for food. Start with 1,000 food in the market and none on adjacent rail. Repeat with all 1,000 on rail. | Both trials end with 888 in the market and 112 on rail. The first sends food out and the second brings it in. |
| A53 · B3 | Turn off **Exchange with transport** for food. Repeat both A52 trials. | Each trial retains its starting stocks. Neither direction moves food. |
| A54 · B3 | Disable all six market exchange settings. Start with 1,000 waste in the market and none on rail. Invoke exchange. Separately have a nearby farm deposit 30 food into the empty market and a home request 10. | Waste balances to 750 in the market and 250 on rail. Direct food transactions succeed, leaving 20 food. |
| A55 · B3, U3 | Inspect two new markets. Disable food exchange at one. Inspect a new port and independently toggle food Import and Export through all four combinations. | Each market starts with six enabled toggles. Only the chosen market’s food setting changes. Waste is automatic. The port starts with both directions off for all five commodities. Each food setting controls only its own direction. |
| A56 · B3, U3, W3 | Set one market to exclude coal and one port to import coal and export steel. Save on Mac, sync and open on iPad. | Both inspectors retain the selected settings. With sufficient capacity and stock, the port imports coal and exports steel. The market skips coal exchange with transport. |

## Evacuation flights

Begin each case with five consecutive successes and force successful launches. Use current home populations for all checks.

| Case | Starting state and action | Expected result |
|---|---|---|
| A57 · S7, U3 | Launch with 120 homes of 10 residents each and 50 people in the pool. | Eight passes board 960. The first 40 homes in the ninth pass each send one more. Exactly 1,000 board, 200 remain housed and the pool stays at 50. Play continues. |
| A58 · S2, S7 | Start with six occupied HH homes A–F in map order, each holding 400 people, and an empty home between F and A. Force starts F then B on two successive flights. | Each flight boards 166 per home plus four extra passengers. The first takes one extra from F, A, B and C. The second takes one extra from B, C, D and E. The empty home is skipped. A–F finish with 67, 66, 66, 67, 67 and 67 residents. |
| A59 · S7, U3 | Launch with 750 housed people and 90 in the pool. | All 840 board. Report 840, add 840 to cumulative evacuations and announce completion. |
| A60 · S7, U3 | Launch with 900 housed people and 100 in the pool. Repeat separately with 101 in the pool. | Both flights carry 1,000. Only the first completes evacuation. The second leaves one person in the pool. |

## Determinism and exact continuation

Use the same simulation rules version throughout. Compare logical simulation state and emitted events, excluding device-specific presentation and sync metadata.

| Case | Starting state and action | Expected result |
|---|---|---|
| A61 · S2, W2 | Generate a village on Mac and iPad with identical options and seed. Apply the same ordered commands and elapsed gameplay intervals for 100 days. Vary redraws and camera movements. | Terrain, settlement and generator state match at creation. Simulation state, events and generator state match after every step. |
| A62 · S2, W3 | Save after multiple shuffles and resource transfers, with competing consumers and a fire partway through its grace period. Continue on Mac and restore on iPad. Apply the same inputs for 1,200 days. | At load the remaining timer, generator state, traversal order and resource search positions match the snapshot. The next draw, resource allocations, fire events and year-end accounts match uninterrupted play at each corresponding step. |
| A63 · S2, S7, W3 | Pause just before an eligible evacuation with occupied homes. Compare an uninterrupted launch with the same command after two save and reload cycles and repeated inspections. | Before the command the generator state is identical. Launch outcome, any boarding order, resulting population by home and subsequent generator state match exactly. |

## World boundaries and random village placement

| Case | Starting state and action | Expected result |
|---|---|---|
| A64 · W1, B2, U1 | On clear land try single track cells at each corner of the interior, then on each outer edge. Repeat at full-map zoom. | The world contains 10,000 cells. Exactly 9,604 are inside the construction boundary. Track is allowed at (1, 1), (1, 98), (98, 1) and (98, 98). No segment can occupy row or column 0 or 99. |
| A65 · W1, B2, U2 | In separate trials preview and place a 4×4 farm at (95, 95), (96, 95) and (95, 96). | Only the first fits, ending at (98, 98). The other previews show the boundary violation. Neither attempt clips the footprint, changes the map or charges the player. |
| A66 · W2 | Supply invalid village sites until the last allowed attempt, then supply a valid one. Repeat with a bare board start. | The village appears on the first terrain with W2 starting stocks and population. Bare board generation skips the search entirely. |
| A67 · W2, S2 | Force every site on the first terrain to fail, including candidates without nearby water. Provide a valid first site on the next terrain. Repeat with identical inputs on Mac and iPad. | The search regenerates terrain exactly once, continues the random sequence and places one complete village. No reserves or registrations carry over. Both devices finish with identical city and generator state. |

## Sustainability thresholds and starvation history

| Case | Starting state and action | Expected result |
|---|---|---|
| A68 · S7 | From a population baseline of 6,000, assess 5,850 and 5,849 in separate trials. | A decline of exactly 2.5% advances the streak. One more person lost resets it and sets the baseline to 5,849. |
| A69 · S7 | From a tracked technology high of 600,000, assess 594,000 and 593,999 separately. | Exactly 1% below the high advances the streak and retains the high. The next unit down resets the streak and rebases to 593,999. |
| A70 · S3, U4, W3 | On day 10 compare homes with `lastStarvationDay` set to `nil` and 0. Save, sync and reopen on the other platform. | The first home shows healthy and the second shows recent starvation, age 10 days, before and after restoration. |
| A71 · S3, U4 | Record starvation on days 12 and 15 in one home. Restore food, inspect on day 34, then demolish and rebuild on the same site. | The recovered home retains day 15 and shows age 19. The replacement starts with empty history and displays as healthy. |

## Temporary pauses and partially blocked routes

| Case | Starting state and action | Expected result |
|---|---|---|
| A72 · S1, U5 | At fast speed with a fire grace timer running, open a blocking dialog, wait 30 seconds and dismiss it. | Day and remaining grace time stay fixed while open. Play resumes at fast speed without catch-up. |
| A73 · S1, U3, U5 | At medium speed edit market permissions, open contextual help and dismiss help before closing the editor. Repeat for a port while manually paused. | Closing help alone leaves time frozen. Closing the market editor restores medium speed. Closing the port editor preserves manual pause. |
| A74 · B2, U2, U5 | At technology zero and slow speed drag track across five cells. Cell 2 is already track, cell 4 holds a building and the rest are clear. Release and wait before confirming. Repeat on Mac and iPad. | Time stays frozen. Preview shows cells 1–3, one reuse and a cost of 2. Confirmation builds cells 1 and 3, deducts 2 once and resumes slow speed. Cells 4 and 5 stay untouched. |
| A75 · B2, U2, U5 | While manually paused, cancel the partial route in A74. Try again starting on the obstruction. | Cancel preserves the map, treasury and manual pause. A blocked first cell gives an explanation and disables confirmation. |
| A76 · B2, U2 | Preview a blocked road or rail route. Adjust it around the obstruction and then cancel. In a separate trial change the validated cost immediately before confirming a partial route. | Adjustment refreshes the preview and price. Cancel makes no edits. A changed price requires a new confirmation before any charge or construction. |

## Simulation speeds

Use a controlled clock starting at a day boundary. Count completed simulation steps after processing the supplied elapsed time.

| Case | Starting state and action | Expected result |
|---|---|---|
| A77 · S1, U5 | Run each default speed separately for one active second, then continue to its full year duration. Repeat with the same elapsed time divided across different numbers of frames. | Slow, Medium and Fast advance 20, 60 and 1,200 days in one second respectively. Each advances exactly 1,200 days over its configured year, independent of frame count. |
| A78 · S1, U5 | Override Medium to 30 seconds per year during development. Run for 15 active seconds, pause for 10 seconds, then resume for 15 active seconds. Restore defaults. | Day counts progress from 600 to 600 to 1,200. Slow and Fast retain their defaults. Restoring Medium returns it to 60 steps per second. |

## Main window and platform-specific interaction

| Case | Starting state and action | Expected result |
|---|---|---|
| A79 · D16, U1 | Center a building with the pollution overlay active. Toggle the left and right sidebars separately and together, then resize the Mac window. | The map fills the available space and retains focus, zoom and overlay. Both sidebars can be reopened independently. |
| A80 · D16, U5 | Hide both sidebars, review recent events, pause and change speed with a construction tool selected. | The bottom-center pane keeps the log and time controls available. Date, treasury and population remain visible. No interaction places a building beneath the pane. |
| A81 · D16–D17, U2 | Open the native building picker on each platform, find a farm and inspect a locked building. | Choices display building icons and accessible names. On iPad, selecting a farm restores the buttons and highlights Essentials. The active choice and unavailable tools are distinguishable. The player can discover the unlock requirement. |
| A82 · D17, U1–U3 | On Mac use pointer and keyboard to build two markets. On iPad mini use touch alone in both landscape orientations. Hold each inspector button and release it, then tap to keep it open. On iPad use the same two sites. Open Housing and dismiss it by touching the map. Verify the camera stays unchanged. Open Essentials, drag a market out of the list, check that the buttons return during the drag, tap the second site and drag on the map to place the second market. Verify only the two drops cost money. On each platform hold on a market to inspect it, release to close the panel, then tap or click to change a trade setting. | Both workflows reach the same city state from the same starting conditions while paused. On iPad a held panel disappears on release. The picker, inspector and time controls are reachable without hover or a hardware keyboard. |

## Local saves and iCloud conflict resolution

| Case | Starting state and action | Expected result |
|---|---|---|
| A83 · W3, W5, U6 | With iCloud available, force a local write failure. Retry successfully while uploads are delayed, then restart the app. | The failed revision never uploads. The retry is playable locally and shows as pending after restart. When iCloud becomes available for uploads, the committed revision syncs. |
| A84 · W5, U6 | Create the conflict in A39. Defer, restart, then choose the older version to continue. Sync and redeliver the two original revisions. | Both versions survive deferral. Both devices recognize the player’s choice. The other version remains recoverable and the resolved conflict stays closed. |
| A85 · W5, U6 | Repeat A39 and keep both as separate cities. Advance one city on Mac, sync and inspect both on iPad. | Two distinct cities appear on each device. Only the selected city advances and each retains its own simulation and generator state. |

## Coal plant loading

| Case | Starting state and action | Expected result |
|---|---|---|
| A86 · B4, D20 | Start with an empty coal plant and one track holding 11 coal. Step once with 0, 17 and 18 jobs on the track in separate trials. Repeat for the west and north connections. | With fewer than 18 jobs, both stocks and pollution stay unchanged. With 18 jobs, the track retains 5 coal and no jobs, the plant receives 6 coal and adds 1 pollution, and taxable jobs increase by 18. |

## Map artwork

| Case | Starting state and action | Expected result |
|---|---|---|
| A87 · D21, D23 | Observe a farm with at most 200 staffed deliveries in the previous year, then one with 201. Advance the productive farm through four crop years in 300-day increments. Inspect both corners of its footprint. | The first farm stays on `farm0`. The productive farm shows all 16 crop stages. Each frame covers all 16 map cells as one sprite. |
| A88 · D21 | Start a fire-station sequence with a funded coverage refresh. Pause during the extended hold at frame 7, save, reopen and resume. Compare with the same active intervals supplied to an uninterrupted city. | The sequence holds on frame 7 during pause and resumes from its saved phase. Both runs show the same frame after equal active time and keep the same gameplay state. |
| A89 · D22 | On day 40 let a commune ship steel and coal together. Let it send coal, send ore or take in waste on day 48. Repeat with no steel on day 40 and with no eligible transfer on day 48. | The first commune shows the campfire alongside the charcoal mound on day 48. Each repeat shows only the mound. |
| A90 · D24 | Let the pottery fail a supply check, then refill its inventory during the closure. Save and reopen after the last closed day. Advance one day to retry. | The pottery shows `pottery0` through the closure and after reopening the save. A successful batch resumes the kiln animation. |
| A98 · D28 | Run pottery for a full month, save and reload, block shipments, then run a month with one missed day. Trigger a shortage across month-end. | Full production shows lower kiln smoke, a backed-up store has no smoke, and partial production shows upper kiln smoke. The shortage retains the productive day count and uses the empty pose. |

## Bulldoze confirmation

| ID | Procedure | Required result |
|---|---|---|
| A91 · D25 | Request demolition of a school and cancel, then repeat and confirm. Demolish a residence. | The school prompt shows 10,000 credits. Cancel leaves the school and treasury intact. Confirm removes the school and charges 10,000. The residence costs 1,000 and needs no additional confirmation. |

## High-tech housing availability

| ID | Procedure | Required result |
|---|---|---|
| A92 · B1 | Check housing tools in a new city, at 299,999 technology, at 300,000 and after falling back to 299,999. Load a low-tech save that previously listed all six tools. | LL, ML and HL are always available. LH, MH and HH are only available at or above 300,000. Loading corrects tool availability and keeps existing high-tech residences. |

## Transport capacity

| ID | Procedure | Required result |
|---|---|---|
| A93 · D26 | Balance a road carrying 16,384 ore against an empty adjoining track. Repeat with extra rail stock on the other side of the road. | In the two-tile case, the track holds 4,096 ore and the road holds 12,288. In the three-tile case, the road and rail share the excess up to their capacities. No ore disappears. |
| A94 · D26 | Connect a full track to a market just below its ore limit, then to a market with an old surplus. Empty the track and exchange again. | Rounding cannot overfill the track. The market cannot grow its surplus and releases ore when the track has room. |
| A95 · D26 | On a wear day, update road and rail tiles with waste at capacity, then with room for one unit. | Material wear does not overfill waste. The first eligible conversion uses the available slot. |
| A96 · D26, W4 | Load a rules-version 1 save with a track holding 15,888 ore. Free space and update the tile, then save and reopen. | Live ore starts at 4,096 and the other 11,792 stays in the saved backlog. Only available space refills, and the remainder survives reopening. |

## Straight-line construction

| ID | Procedure | Required result |
|---|---|---|
| A97 · D27, U2 | Select Power Line or Park and drag diagonally, first mostly horizontally and then mostly vertically. Include a matching tile and an obstruction in separate trials. | The preview stays on one axis. Matching tiles are free, the obstruction stops the line, and confirming charges only new tiles. Power lines join the grid after placement. |

## Shared power requests

| ID | Procedure | Required result |
|---|---|---|
| A100 · D30 | Request 100 power when eligible grids have 90 and 30 remaining. Repeat with one grid able to supply all 100, with two providers on the same grid, and with too little total power. Test a full HL in reach of two 480-output wooden windmills. | The split is 75 and 25. Use a single grid when possible, count shared grids once, and preserve remaining supply if a request fails. A full HL can draw 315 units from each windmill for its basic demand. |

## Decisions before treating results as binding

Review the overlay rate (B4). Record agreed changes in the [decision log](decisions.md) and update the affected cases. For disputed behavior, compare the smallest reproducible case against a runnable reference build before changing the baseline.
