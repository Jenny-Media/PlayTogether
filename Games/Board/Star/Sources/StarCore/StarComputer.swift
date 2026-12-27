import BoardKit

extension StarGame {
    /// Search each reachable landing once. The first route there uses the
    /// fewest jumps. Fixed hole and direction order makes equal choices stable.
    public func computerMove(difficulty requested: BoardDifficulty = .medium) -> StarMove? {
        let difficulty = requested.standardLevel
        guard let seat = turn else { return nil }
        let home = homeCamp(for: seat)
        let goal = targetCamp(for: seat)
        let targets = StarPosition.camps[goal]
        let missing = targets.filter { piece(at: $0) != seat }
        let empty = missing.filter { piece(at: $0) == nil }
        let aim = empty.isEmpty ? missing : empty
        var best: StarMove?
        var bestScore = Int.min

        func distance(_ point: StarPoint) -> Int {
            aim.map { other in
                let q = point.q - other.q, r = point.r - other.r
                return max(abs(q), abs(r), abs(q + r))
            }.min() ?? 0
        }

        func score(_ from: StarPoint, _ to: StarPoint) -> Int {
            let start = from.rotated(by: -home), finish = to.rotated(by: -home)
            let entered = (finish.r < -4 ? 1 : 0) - (start.r < -4 ? 1 : 0)
            if entered == 1, missing.count == 1 { return Int.max }
            let advance = start.r - finish.r
            let centerGain = abs(start.q * 2 + start.r) - abs(finish.q * 2 + finish.r)
            let approach = distance(from) - distance(to)
            let reversal = moves.suffix(seatCount * 2).contains { $0.path.first == to && $0.path.last == from }
            // With only two players there are fewer bridges through the
            // middle. Keep the back marbles close to the central lanes.
            if difficulty == .easy {
                let formation = seatCount == 2 ? start.r * 7 + centerGain * 4 : start.r * 5 + centerGain * 2
                return entered * 200 + advance * 32 + approach * 48 + formation - (reversal ? 200 : 0)
            }
            if difficulty == .hard {
                // Clear the back of the formation and fill the far end of the goal
                // before occupying its entrance. Avoid retreating out of camp.
                let depth = max(0, -finish.r - 4) - max(0, -start.r - 4)
                let formation = seatCount >= 4 ? start.r * 32 + centerGain * 18 : start.r * 24 + centerGain * 14
                return advance * 64 + approach * 16 + formation
                    + entered * 80 + depth * 32 - (reversal ? 300 : 0)
            }
            let formation = seatCount == 2 ? start.r * 15 + centerGain * 10 : start.r * 5 + centerGain * 2
            return entered * 240 + approach * 80 + advance * 32 + formation - (reversal ? 200 : 0)
        }

        func consider(_ path: [StarPoint]) {
            guard let from = path.first, let to = path.last else { return }
            let value = score(from, to)
            let easyJumps = seatCount == 2 ? 3 : 2
            if difficulty == .easy && path.count - 1 > easyJumps && value != Int.max { return }
            if value > bestScore {
                best = StarMove(path: path)
                bestScore = value
            }
        }

        for origin in StarPoint.all where piece(at: origin) == seat {
            for step in position.steps(from: origin) { consider([origin, step]) }
            var queue = [[origin]]
            var seen: Set<StarPoint> = [origin]
            var index = 0
            while index < queue.count {
                let path = queue[index]
                index += 1
                guard let hole = path.last else { continue }
                for landing in position.jumps(from: hole, origin: origin) where seen.insert(landing).inserted {
                    let next = path + [landing]
                    consider(next)
                    queue.append(next)
                }
            }
        }
        return best
    }
}
