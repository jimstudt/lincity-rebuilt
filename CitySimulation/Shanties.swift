extension Simulation {
    mutating func updateShanties() {
        let communes = world.buildings.values.count { $0.kind == .commune }
        let target = (populationPool - 5 * communes - 150) / 50
        let current = world.shanties.count
        if target > current {
            let start = randomPosition()
            let cluster = current > 0 && random.index(upperBound: 8) != 0
            let anchor = start.spiralSearch {
                cluster ? world.shanties.contains($0) : world.buildings[$0]?.kind == .market
            }
            guard let anchor,
                let site = anchor.spiralSearch(where: { point in
                    point.x > 1 && point.y > 1 && point.x < 98 && point.y < 98
                        && point.square(side: 2).allSatisfy { world[$0].isClear }
                })
            else { return }
            for cell in site.square(side: 2) { world[cell].terrain = .shanty(origin: site) }
        } else if current > 0 && (target < current - 1 || random.index(upperBound: 100) == 10) {
            let start = randomPosition()
            guard let origin = start.spiralSearch(where: { world.shanties.contains($0) }) else { return }
            for cell in origin.square(side: 2) {
                world[cell].terrain = .burnt
                world[cell].coverage = []
            }
        }
    }

    mutating func updateShanty(at point: Position) {
        withdraw(.food, amount: 50, at: point)
        if withdraw(.goods, amount: 50, at: point) {
            accounts.taxableGoods = max(0, accounts.taxableGoods - 100)
        }
        withdraw(.ore, amount: 10, at: point)
        withdraw(.steel, amount: 1, at: point)
        if withdraw(.jobs, amount: 5, at: point) {
            accounts.taxableJobs = max(0, accounts.taxableJobs - 10)
        }
        if withdraw(.coal, amount: 1, at: point) {
            accounts.taxableCoal = max(0, accounts.taxableCoal - 2)
        }
        world[day.isMultiple(of: 2) ? point : point.offset(1, 1)].pollution += 1
    }
}

extension Position {
    fileprivate func spiralSearch(where matches: (Position) -> Bool) -> Position? {
        var point = self
        for length in stride(from: 1, to: 2 * Simulation.worldSide, by: 2) {
            let legs = [(-1, 0, length), (0, -1, length), (1, 0, length + 1), (0, 1, length + 1)]
            for (dx, dy, steps) in legs {
                for _ in 0..<steps {
                    point = point.offset(dx, dy)
                    if point.isBuildable && matches(point) { return point }
                }
            }
        }
        return nil
    }
}
