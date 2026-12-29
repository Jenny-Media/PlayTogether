import BoardKit

extension StarGame {
    /// Search each reachable landing once. The first route there uses the
    /// fewest jumps. Fixed hole and direction order makes equal choices stable.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> StarMove? {
        guard let seat = turn else { return nil }
        if difficulty == .ultimate { return race(for: seat) }
        if difficulty == .easy || difficulty == .medium {
            return leadingRoutes(for: seat, style: difficulty == .easy ? .easy : .medium, limit: 1).first?.move
        }
        if seatCount == 6 {
            // Five replies can completely change the bridges. Hard follows
            // the three most promising routes, Expert considers more alternatives.
            return plan(for: seat, width: difficulty == .hard ? 3 : 9, reply: .medium, risk: 1)
        }
        if difficulty == .expert {
            return plan(for: seat, width: seatCount == 2 ? 4 : 5,
                        reply: seatCount == 2 ? .advanced : .medium, risk: 2)
        }

        // Hard estimates the next jump with the other marbles in place.
        let routes = leadingRoutes(for: seat, style: .advanced, limit: 5)
        var best: StarMove?
        var bestScore = Int.min
        for route in routes {
            if route.score == Int.max { return route.move }
            var projected = position
            guard projected.play(route.move, by: seat) else { continue }
            let progress = projected.forwardJump(for: seat, home: homeCamp(for: seat))
            let value = route.score + progress * (seatCount == 2 ? 9 : 24)
            if value > bestScore {
                bestScore = value
                best = route.move
            }
        }
        return best
    }

    /// Compare a round of replies and our best continuation. Risk is the
    /// fraction of the strongest rival's gain to subtract, in tenths.
    private func plan(for seat: Int, width: Int, reply: Style, risk: Int) -> StarMove? {
        var best: StarMove?
        var bestScore = Int.min
        for route in leadingRoutes(for: seat, style: .advanced, limit: width) {
            if route.score == Int.max { return route.move }
            let value = route.score + forecast(after: route.move, by: seat, style: reply, risk: risk)
            if value > bestScore {
                bestScore = value
                best = route.move
            }
        }
        return best
    }

    private func forecast(after move: StarMove, by seat: Int, style: Style, risk: Int) -> Int {
        var game = self
        guard game.play(move, by: seat) else { return 0 }
        var strongest = 0
        for _ in 1..<seatCount {
            guard let rival = game.turn, rival != seat else { break }
            guard let reply = game.leadingRoutes(for: rival, style: style, limit: 1).first,
                  game.play(reply.move, by: rival) else { return 0 }
            strongest = max(strongest, min(reply.score, 2_000))
        }
        if game.winner != nil { return -1_000 }
        guard game.turn == seat,
              let next = game.leadingRoutes(for: seat, style: .advanced, limit: 1).first else { return 0 }
        // Discount the uncertain follow-up. Never do arithmetic on the win sentinel.
        return next.score == Int.max ? 1_000 : next.score * 3 / 5 - strongest * risk / 10
    }

    // Ultimate models a direct racer independently of the playable Medium level.
    private enum Style { case easy, direct, medium, advanced }

    private typealias Route = (move: StarMove, score: Int)

    /// Static scores only. Forecasts use the same routes without further lookahead.
    private func leadingRoutes(for seat: Int, style: Style, limit: Int) -> ArraySlice<Route> {
        let home = homeCamp(for: seat)
        let goal = targetCamp(for: seat)
        let targets = StarPosition.camps[goal]
        let missing = targets.filter { piece(at: $0) != seat }
        let empty = missing.filter { piece(at: $0) == nil }
        let aim = empty.isEmpty ? missing : empty
        var routes: [Route] = []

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
            if style == .easy {
                let formation = seatCount == 2 ? start.r * 7 + centerGain * 4 : start.r * 5 + centerGain * 2
                return entered * 200 + advance * 32 + approach * 48 + formation - (reversal ? 200 : 0)
            }
            if style == .advanced {
                // Clear the back of the formation and fill the far end of the goal
                // before occupying its entrance. Avoid retreating out of camp.
                let depth = max(0, -finish.r - 4) - max(0, -start.r - 4)
                let formation = seatCount >= 4 ? start.r * 32 + centerGain * 18 : start.r * 24 + centerGain * 14
                return advance * 64 + approach * 16 + formation
                    + entered * 80 + depth * 32 - (reversal ? 300 : 0)
            }
            if style == .medium && seatCount != 6 {
                let formation = start.r * 18 + centerGain * 10
                return entered * 160 + approach * 48 + advance * 48 + formation - (reversal ? 250 : 0)
            }
            let formation = style == .medium ? start.r * 15 + centerGain * 10 : start.r * 5 + centerGain * 2
            return entered * 240 + approach * 80 + advance * 32 + formation - (reversal ? 200 : 0)
        }

        // Limit Easy's opening combinations by full rounds so every seat
        // gets the same window. Crowded boards offer longer bridges sooner.
        let opening = moves.count / seatCount < (seatCount == 2 ? 28 : 16)
        let easyJumps = (seatCount == 2 ? 3 : 2) - (opening ? 1 : 0)

        func consider(_ path: [StarPoint]) {
            guard let from = path.first, let to = path.last else { return }
            let value = score(from, to)
            if style == .easy && path.count - 1 > easyJumps && value != Int.max { return }
            if limit == 1, let best = routes.first {
                guard value > best.score else { return }
                routes.removeLast()
            }
            routes.append((StarMove(path: path), value))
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
        if limit > 1 { routes.sort { $0.score > $1.score } }
        return routes.prefix(limit)
    }
}

private extension StarPosition {
    func forwardJump(for seat: Int, home: Int) -> Int {
        var best = 0
        for (origin, owner) in marbles where owner == seat {
            let start = origin.rotated(by: -home).r
            var pending = [origin]
            var seen: Set<StarPoint> = [origin]
            while let current = pending.popLast() {
                for next in jumps(from: current, origin: origin) where seen.insert(next).inserted {
                    best = max(best, start - next.rotated(by: -home).r)
                    pending.append(next)
                }
            }
        }
        return best
    }
}

private extension StarGame {
    /// Infer which opponents tend to plan ahead solely from public
    /// moves. Model the most frequent deviation from a direct approach.
    private func planner(against seat: Int) -> Int? {
        let start = max(0, moves.count - 4 * seatCount)
        var past = replay(through: start)
        var deviations = [Int](repeating: 0, count: seatCount)
        for move in moves.dropFirst(start) {
            guard let player = past.turn else { break }
            if player != seat, let predicted = past.leadingRoutes(for: player, style: .direct, limit: 1).first,
               predicted.move != move { deviations[player] += 1 }
            guard past.play(move, by: player) else { break }
        }
        guard let rival = deviations.indices.max(by: { deviations[$0] < deviations[$1] }),
              deviations[rival] >= 2 else { return nil }
        return rival
    }

    /// Project complete rotations, retaining several possible plans into
    /// the next round. Never assume that a bridge survives the other turns.
    func race(for seat: Int) -> StarMove? {
        let budget = PracticeBudget()
        let rivalPlanner = seatCount == 6 ? planner(against: seat) : nil
        var plans = [(game: StarGame, first: StarMove?, score: Int)]()
        plans.append((self, nil, 0))
        var best: StarMove?
        for round in 0..<budget.limit(seatCount == 6 ? 4 : 3) {
            var next = [(game: StarGame, first: StarMove?, score: Int)]()
            let discount = seatCount == 6 ? [100, 84, 64, 44][round] : [100, 72, 48][round]
            for plan in plans {
                let width = budget.limit(round == 0 ? (seatCount == 6 ? 16 : 12) : 5)
                let routes = plan.game.leadingRoutes(for: seat, style: .advanced, limit: width)
                for route in routes {
                    if budget.shouldStop { return Task.isCancelled ? nil : best ?? routes.first?.move }
                    let first = plan.first ?? route.move
                    if route.score == Int.max { return first }
                    var game = plan.game
                    guard game.play(route.move, by: seat) else { continue }
                    var gain = route.score
                    var biggestReply = 0
                    for _ in 1..<seatCount {
                        guard let rival = game.turn, rival != seat else { break }
                        let policy: Style = seatCount == 2 ? .advanced : .direct
                        guard let reply = game.leadingRoutes(for: rival, style: policy, limit: 1).first else { break }
                        var move = reply.move
                        if rival == rivalPlanner && round < 3 && !budget.shouldStop {
                            move = game.plan(for: rival, width: 5, reply: .direct, risk: 0) ?? move
                        }
                        if rival == rivalPlanner, let from = move.path.first, let to = move.path.last {
                            let home = homeCamp(for: rival)
                            let advance = from.rotated(by: -home).r - to.rotated(by: -home).r
                            gain -= 40 * advance
                        }
                        guard game.play(move, by: rival) else { break }
                        biggestReply = max(biggestReply, min(2000, reply.score))
                    }
                    if game.winner != nil {
                        gain = -20_000
                    } else {
                        gain -= seatCount == 2 ? biggestReply * 3 / 4 : biggestReply / 6
                    }
                    next.append((game, first, plan.score + gain * discount))
                }
            }
            next.sort { $0.score > $1.score }
            guard let leader = next.first else { break }
            best = leader.first
            plans = Array(next.lazy.filter { $0.game.turn == seat }.prefix(budget.limit(8)))
        }
        return best
    }
}
