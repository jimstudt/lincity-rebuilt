# User manual notes

## Use a market between tracks and roads

Tracks, roads, and railways share raw quantities with adjoining transport tiles, up to each tile's limit. A track holds 1,024 waste and a road holds 5,120. A track can reach its limit and burn waste while an adjacent road still has room. The same hard limits apply to ore and other resources.

To connect a neighborhood’s tracks to a road or rail network through a market, end the two routes at separate edges of the market. Leave a gap between the routes so their tiles never touch along an edge. The market then exchanges stock with each route according to its capacity, letting the road or railway hold a larger share. Waste always participates. For other resources, use the market’s **Exchange with transport** settings.

Use hold-to-inspect to check **Inventory / capacity** on each side. Waste can still back up if the district produces more than the network carries away or its waste facilities can take.

[Distribution and trade rules](buildings-and-resources.md#b3--distribution-and-trade)

## Explain waste and pollution separately

- **Waste is inventory.** When a building draws goods from a market, the waste goes into that market. When it draws goods from transport, the game tries to put the waste on adjoining transport. Explain how to follow waste using **Inventory / capacity**, how communes can take waste directly from nearby markets, and where to connect transport to landfills and recycling centres.
- **Pollution is a condition of the map tile.** Explain how workshops and waste burning on full transport add it, how it spreads and sometimes dissipates, and how it affects residents. Parks remove one pollution point from their own tile every other city day while the tile is above 10. A commune can take waste, and its tiles only gain park cleanup once it turns into parkland.
- **Show where the two meet.** Use a track already at its waste limit as the example. Its waste inventory can fall as the tile’s pollution rises. Pair the inventory readout with the **Pollution** layer so players can see both effects.

[Distribution and trade rules](buildings-and-resources.md#b3--distribution-and-trade) · [Simulation rules](simulation.md)

## Explain industrial power and substations

- **Show the supply path.** Connect a generator to a substation’s grid. Industry and recycling centres draw power from a substation within 9 cells on each axis, measured from the upper-left tiles. The substation serves buildings across that area without running a power line to each one.
- **Compare the two windmill designs.** Both can power nearby homes, farms, and mills directly. A modern turbine built at 450,000 technology or higher needs a wired connection to the substation’s grid to supply industry, even if it already sits inside the substation’s coverage area.
- **Show where the wire connects.** For both a modern windmill and a substation, connect to the upper-left tile from directly north or west. A line can also jump a single intervening road, track, rail, or water tile in that direction.
- **Show access and available supply separately.** The **Power** layer can show industrial access even when the grid has too little spare electricity for a full batch. At 450,000 technology, one turbine produces 652 power units per day. Light industry requests 2,250 for a powered batch without steel, or 4,500 with steel.

[Electricity rules](buildings-and-resources.md#b4--electricity)

## Explain why production varies

- **Separate small batches from missed batches.** Explain what sets each building’s output per batch, what stops it from producing, and where inputs and outputs move. Show how to check local inventory, job supply, power or fuel, and whether full output storage is blocking another batch. Give the reporting period and explain what the activity percentage measures. A factory’s last batch is one production event. Its monthly table counts the batches that made output over the last completed month.
- **Light Industry.** A base batch turns 125 ore into 225 goods. Adding 12 steel doubles the output to 450. Grid power quadruples either result to 900 or 1,800 and requires another 125 ore. Use **Goods Batches Last Month** to show the mix. A factory with 125–249 ore makes an unpowered batch even if the grid has spare power.
- **Heavy Industry.** Available ore and jobs set the batch size, up to 36 steel. The furnace first tries grid power and can burn coal for the same yield. If neither can cover the batch, the furnace makes at most one fifth as much steel while using the same ore. Use **Last steel batch** and **Last batch fuel** for the latest result, and **Steel Batches Last Month** to compare batch counts and steel made by fuel source.
- **Farm activity and food output.** Daily food output varies with labor and power. A full crew produces 137 food without power or 550 plus the farm’s construction-technology bonus with power. The farm’s annual activity bar counts days with a successful staffed delivery. Explain that two farms with the same annual activity can deliver different amounts of food.

[Production and service rules](buildings-and-resources.md#b5--production-and-services)

## Explain births and deaths per residence

- **Births are rolled per building.** Each occupied residence that was fed and employed gets one birth roll per city day. An HH with 300 residents and an ML with 50 both start at 1 in 100 per building per day. The HH therefore has one-sixth as many expected births per resident under the same conditions. Health coverage, crowding, and getting goods with extra power can lower the birth odds.
- **Mortality depends on occupancy and housing type.** One daily roll covers natural and pollution deaths. At zero pollution, a fed HH with 300 residents has about a 1 in 440 chance of a natural death per day, versus 1 in 653 for a fed ML with 50 residents. The atlas compares all six types at their own crowding thresholds, so call out that occupancy matters when comparing individual buildings.
- **Explain the separate risks.** Pollution makes the death roll more dangerous, and health coverage reduces pollution deaths. Hunger adds a separate 1 in 20 daily starvation roll and raises the next day’s mortality risk. Overcrowding can also move a resident into the unhoused pool, which leaves the total population unchanged.

[Population and welfare](simulation.md#s3--population-and-welfare)
