import BoardKit

/// Search our move and the opponent's replies from public rank possibilities.
/// Group combat outcomes that leave the same board instead of inventing a
/// single hidden deployment. Rank frequencies approximate exchange odds.
struct HiddenDuel {
    private let view: JunqiView
    private let board: JunqiBoard
    private let seat: Int
    private let rivals: [Int]
    private let goals: [Int]
    private let army: HiddenArmy
    private let home: Int
    private static let victory = 100_000
    private let turns: Int

    init?(view: JunqiView, seat: Int) {
        guard let army = view.hiddenArmy(),
              let home = view.pieces.firstIndex(of: JunqiPiece(owner: seat, rank: .flag)) else { return nil }
        self.army = army
        self.home = home
        self.view = view
        self.seat = seat
        board = view.board
        turns = JunqiGame.movesPerSeat * 2 - view.moveCount
        rivals = view.board.points.filter { view.pieces[$0]?.owner == 1 - seat }
        goals = rivals.filter { army.options[$0].contains(.flag) }
    }

    func choose(budget: PracticeBudget) -> JunqiMove? {
        var best: JunqiMove?
        var high = Int.min
        for p in board.points {
            guard let piece = view.pieces[p], piece.owner == seat, let rank = piece.rank else { continue }
            for t in board.targets(from: p, for: seat, pieces: view.pieces) {
                let move = JunqiMove.move(from: p, to: t)
                if budget.shouldStop { return Task.isCancelled ? nil : best ?? move }
                if army.options[t] == [.flag] { return move }
                let score = evaluate(from: p, to: t, rank: rank)
                if score > high {
                    best = move
                    high = score
                }
            }
        }
        return Task.isCancelled ? nil : best
    }

    /// Medium and Hard keep their own positional scores. Only veto an
    /// immediate loss if every supported exchange leaves a winning reply.
    /// A flag attempt, a possible blockade or the last ply can still save us.
    func losesOnReply(from: Int, to: Int, rank: JunqiRank) -> Bool {
        guard turns > 1 else { return false }
        for battle in outcomes(rank, at: to) {
            if battle == .flagCaptured { return false }
            var position = view.pieces
            JunqiBattle.apply(battle, from: from, to: to, on: &position)
            let possible = army.after(battle, attacking: to, with: rank)
            if !bestReply(on: position, destination: to, army: possible).forcedWin { return false }
        }
        return true
    }

    func ranks(at point: Int) -> [JunqiRank] { army.options[point] }

    private func distance(_ p: Int) -> Int {
        goals.map { distance(p, to: $0) }.min() ?? 20
    }

    private func distance(_ p: Int, to q: Int) -> Int {
        let w = board.columns
        return abs(p / w - q / w) + abs(p % w - q % w)
    }

    private func evaluate(from: Int, to: Int, rank: JunqiRank) -> Int {
        let defenders = army.options[to]
        var wins = 0, trades = 0, loss = 0, flags = 0, material = 0
        let weights = army.weights(at: to)
        for target in defenders {
            let copies = target == .mine ? weights.mine : weights.other
            switch JunqiBattle.resolve(rank, against: target) {
            case .flagCaptured: flags += copies
            case .attackerWins:
                wins += copies
                material += copies * target.material
            case .bothRemoved:
                trades += copies
                material += copies * (target.material - rank.material)
            case .defenderWins:
                loss += copies
                material -= copies * rank.material
            }
        }
        let count = max(1, wins + trades + loss + flags)
        var value = turns <= 2 ? 0 : material * 3 / 2
        // A move that wins in every supported outcome outranks any
        // positional score, including an attack on a possible flag.
        var certainWin = true, certainLoss = flags == 0
        func search(_ battle: JunqiBattle?) -> Int {
            var position = view.pieces
            JunqiBattle.apply(battle, from: from, to: to, on: &position)
            let survives = battle == .attackerWins || battle == nil
            let possible = army.after(battle, attacking: to, with: rank)
            let reply = bestReply(on: position, destination: to, army: possible)
            if !reply.forcedWin { certainLoss = false }
            if reply.exits.isEmpty { return Self.victory }
            certainWin = false
            if reply.wins { return -Self.victory }
            // Prefer keeping a trapped army boxed in. Do not count an
            // uncertain blockade as a guaranteed victory.
            let pressure = possible.blockadeValue(at: reply.exits, victory: Self.victory)
            if turns <= 2 { return pressure }
            // Recapture also destroys the value of the planned route.
            var gain = pressure - reply.damage - reply.recapture
            if survives {
                let after = distance(to), progress = distance(from) - after
                let follow = board.targets(from: to, for: seat, pieces: position)
                let nearest = follow.map(distance).min() ?? after
                gain += 5 * progress - 10 * after + 22 * (after - nearest)
                if nearest == 0 { gain += 1_000 }
                if nearest == 1 { gain += 100 }
                if after == 1 { gain += 1_000 }
                if rank == .engineer { gain += 50 * progress }
                if board.camps.contains(to) { gain += 70 }
                if distance(from, to: home) == 1 { gain -= 250 }
                if battle != nil && board.home(for: seat).prefix(13).contains(to) { gain += 400 }
                if board.headquarters.contains(to) { gain -= rank.material }
                if progress > 0 { gain += 10 * rank.strength }
            }
            return gain
        }
        if defenders.isEmpty { value += search(nil) }
        if wins > 0 { value += wins * search(.attackerWins) }
        if trades > 0 { value += trades * search(.bothRemoved) }
        if loss > 0 { value += loss * search(.defenderWins) }
        if certainWin { return Int.max }
        // Prefer even a risky escape to losing in every branch. Keep
        // terminal outcomes separate from exchange and repetition scores.
        if certainLoss { return Int.min + 1 }
        if flags > 0 {
            // The opposing flag occupies exactly one of the remaining HQs.
            // Never dilute that chance by counting all possible decoys.
            let miss = value / max(1, count - flags)
            // Prefer a live defense over a coin toss when missing would lose.
            return (Self.victory - 10_000 + (goals.count - 1) * miss) / max(1, goals.count)
        }
        if turns <= 2 { return value / count }
        let exchangeCost = defenders.isEmpty ? 0 : 40
        let repeatCost = view.repeatedRoute(from: from, to: to) * 140
        let reversal = view.reversedRecentMove(from: from, to: to) ? 180 : 0
        return value / count - exchangeCost - repeatCost - reversal
    }

    private struct Reply {
        var exits = [Int]()
        var wins = false
        var forcedWin = false
        // Sum of rank-copy fractions that can take or trade the mover,
        // one term per origin. A pressure estimate, not a probability.
        // LCM of 1...25. Every feasible number of rank copies divides
        // this unit exactly, including when several fractions total one.
        static let full: Int64 = 26_771_144_400
        var coverage: Int64 = 0
        var damage = 0
        var recapture = 0
    }

    /// Two independently mobile units cannot both be captured in one reply.
    /// Moving into an empty camp can block its entrance, so require at least
    /// one other destination before skipping the full immobilization check.
    private func secureMobility(_ position: [JunqiPiece?]) -> Bool {
        var units = 0
        var firstTarget: Int?
        var independent = false
        for p in board.points where position[p]?.owner == seat {
            let targets = board.targets(from: p, for: seat, pieces: position)
            guard let first = targets.first else { continue }
            units += 1
            if firstTarget == nil { firstTarget = first }
            if targets.count > 1 || firstTarget != first || !board.camps.contains(first) {
                independent = true
            }
            if units >= 2 && independent { return true }
        }
        return false
    }

    private func bestReply(on position: [JunqiPiece?], destination: Int, army: HiddenArmy) -> Reply {
        let checkMobility = turns > 1 && !secureMobility(position)
        var reply = Reply()
        for p in rivals where position[p]?.owner == 1 - seat && !board.headquarters.contains(p) {
            let options = army.options[p]
            guard options.contains(where: { $0.mobile }) else { continue }
            var next = position
            // Engineers can also follow every ordinary route. Enumerate the
            // union once, then restrict bent routes to actual engineers.
            let engineer = options.contains(.engineer)
            next[p] = JunqiPiece(owner: 1 - seat, rank: engineer ? .engineer : .platoon)
            let targets = board.targets(from: p, for: 1 - seat, pieces: next)
            guard !targets.isEmpty else { continue }
            reply.exits.append(p)
            if turns == 1 { continue }
            var normal: [Int]?
            for t in targets {
                let victim = position[t]?.rank
                let danger = distance(t, to: home)
                if danger == 2 { reply.damage = max(reply.damage, 400) }
                if victim == nil && !checkMobility && danger != 1 { continue }
                if engineer && normal == nil {
                    next[p] = JunqiPiece(owner: 1 - seat, rank: .platoon)
                    normal = board.targets(from: p, for: 1 - seat, pieces: next)
                }
                let detour = normal?.contains(t) == false
                // A reply must be legal and decisive for every remaining
                // rank at its origin to prove defeat. A bent railway alone
                // proves nothing unless the piece must be an engineer.
                let guaranteed = options.allSatisfy { $0.mobile && (!detour || $0 == .engineer) }
                if victim == .flag {
                    reply.wins = true
                    if guaranteed { reply.forcedWin = true; return reply }
                    continue
                }
                var forcesLoss = checkMobility && guaranteed
                var removals = 0, damage = 0, tested = Set<JunqiBattle?>()
                for attacker in options where attacker.mobile && (!detour || attacker == .engineer) {
                    let battle = victim.map { JunqiBattle.resolve(attacker, against: $0) }
                    // A surviving intruder can attack the flag next turn.
                    if danger == 1 && (battle == nil || battle == .attackerWins) { damage += 2_500 }
                    if t == destination && (battle == .attackerWins || battle == .bothRemoved) {
                        removals += 1
                    }
                    if let victim {
                        if battle == .attackerWins { damage += victim.material }
                        if battle == .bothRemoved { damage += max(0, victim.material - attacker.material / 2) }
                    }
                    if checkMobility && tested.insert(battle).inserted {
                        var after = position
                        JunqiBattle.apply(battle, from: p, to: t, on: &after)
                        if view.canPlay(seat, on: after) {
                            forcesLoss = false
                        } else {
                            reply.wins = true
                        }
                    }
                }
                if forcesLoss { reply.forcedWin = true; return reply }
                if removals > 0 {
                    reply.coverage += (Reply.full / Int64(options.count)) * Int64(removals)
                }
                let risk = damage / options.count
                reply.damage = max(reply.damage, risk)
                if t == destination { reply.recapture = max(reply.recapture, risk) }
            }
        }
        return reply
    }
}

extension HiddenDuel {
    /// Only the simulator may propose a change. A batch missing a rare
    /// deployment does not establish that a tactical opportunity is gone
    /// or that an opponent's reply is impossible.
    func allowsReplacement(of incumbent: JunqiMove, with proposal: JunqiMove) -> Bool {
        canYield(incumbent) && canChallenge(proposal)
    }

    private func outcomes(_ rank: JunqiRank, at point: Int) -> Set<JunqiBattle?> {
        let defenders = army.options[point]
        if defenders.isEmpty { return [nil] }
        return Set(defenders.map { JunqiBattle.resolve(rank, against: $0) })
    }

    private func canYield(_ move: JunqiMove) -> Bool {
        guard case let .move(from, to) = move, let rank = view.pieces[from]?.rank else { return false }
        let battles = outcomes(rank, at: to)
        if battles.contains(.flagCaptured) { return false }
        for battle in battles {
            var position = view.pieces
            JunqiBattle.apply(battle, from: from, to: to, on: &position)
            let possible = army.after(battle, attacking: to, with: rank)
            // One feasible deployment must be able to close *all* exits.
            let exits = rivals.filter { !board.exits(from: $0, for: 1 - seat, pieces: position).isEmpty }
            if possible.canBlockade(at: exits) { return false }
            // Keep a certain capture with no recapture or winning reply
            // while a material advantage still matters before the move cap.
            if battles == [.attackerWins] && turns > 2 {
                let reply = bestReply(on: position, destination: to, army: possible)
                if !reply.wins && reply.coverage == 0 { return false }
            }
        }
        return true
    }

    private func canChallenge(_ move: JunqiMove) -> Bool {
        guard case let .move(from, to) = move, let rank = view.pieces[from]?.rank else { return false }
        let battles = outcomes(rank, at: to)
        if battles == [.defenderWins] { return false }
        if turns == 1 { return true }
        for battle in battles where battle != .flagCaptured {
            var position = view.pieces
            JunqiBattle.apply(battle, from: from, to: to, on: &position)
            let possible = army.after(battle, attacking: to, with: rank)
            let reply = bestReply(on: position, destination: to, army: possible)
            // Reject any possible immediate loss. For material, use a
            // softer cutoff of one full attacker's worth of pressure.
            if reply.wins || reply.coverage >= Reply.full { return false }
        }
        return true
    }
}
