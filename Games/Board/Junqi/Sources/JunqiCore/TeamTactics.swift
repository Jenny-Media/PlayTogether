import BoardKit

/// Search our move and the next reply. Extend through the rotation
/// for direct flag attacks and the loss of our last movable piece.
struct TeamTactics {
    private static let victory = TeamDefense.full
    private let board: JunqiBoard
    private let view: JunqiView
    private let seat, next, partner, turns: Int
    private let armies: [HiddenArmy]
    private let rivals, allies, goals, homes: [Int]
    private let laterAttackers: [Int]
    private let mobileUnits: Int

    init?(view: JunqiView, seat: Int) {
        guard let armies = view.teamArmies() else { return nil }
        self.armies = armies
        self.view = view
        self.seat = seat
        next = (seat + 1) % 4
        partner = (seat + 2) % 4
        board = view.board
        turns = 4 * JunqiGame.movesPerSeat - view.moveCount
        func pieces(_ side: Int) -> [Int] {
            view.board.points.filter { view.pieces[$0]?.owner.map { $0 % 2 == side % 2 } == true }
        }
        func flag(_ p: Int) -> Bool {
            guard let owner = view.pieces[p]?.owner else { return false }
            return armies[owner].options[p].contains(.flag)
        }
        rivals = pieces(seat + 1)
        allies = pieces(seat)
        mobileUnits = allies.count {
            view.pieces[$0]?.owner == seat && view.pieces[$0]?.rank?.mobile == true
                && !view.board.headquarters.contains($0)
        }
        goals = rivals.filter(flag)
        homes = allies.filter(flag)

        // Headquarters have only direct roads. Our move can remove an
        // attacker, but cannot open or block a route to a known flag.
        let flags = homes.filter { view.pieces[$0]?.rank == .flag || armies[(seat + 2) % 4].options[$0] == [.flag] }
        let later = (seat + 3) % 4
        var probe = view.pieces
        laterAttackers = turns < 4 ? [] : rivals.filter { p in
            guard view.pieces[p]?.owner == later, armies[later].options[p].allSatisfy(\.mobile) else { return false }
            probe[p] = JunqiPiece(owner: later, rank: .platoon)
            return view.board.targets(from: p, for: later, pieces: probe).contains(where: flags.contains)
        }
    }

    func choose(budget: PracticeBudget) -> JunqiMove? {
        var best: JunqiMove?, high = Int.min
        for p in allies where view.pieces[p]?.owner == seat {
            guard let rank = view.pieces[p]?.rank else { continue }
            for t in view.targets(from: p) {
                let action = JunqiMove.move(from: p, to: t)
                if budget.shouldStop { return Task.isCancelled ? nil : best ?? action }
                let value = evaluate(p, t, rank)
                if value == Int.max { return action }
                if value > high { high = value; best = action }
            }
        }
        return Task.isCancelled ? nil : best
    }

    private func distance(_ p: Int, _ targets: [Int]) -> Int {
        let w = board.columns
        return targets.map { abs(p / w - $0 / w) + abs(p % w - $0 % w) }.min() ?? 20
    }

    private func evaluate(_ p: Int, _ t: Int, _ rank: JunqiRank) -> Int {
        let owner = view.pieces[t]?.owner
        let defenders = owner.map { armies[$0].options[t] } ?? []
        var sum = 0, wins = 0, trades = 0, losses = 0, flags = 0
        for victim in defenders {
            switch JunqiBattle.resolve(rank, against: victim) {
            case .flagCaptured: flags += 1
            case .attackerWins: wins += 1; sum += victim.material
            case .bothRemoved: trades += 1; sum += victim.material - rank.material
            case .defenderWins: losses += 1; sum -= rank.material
            }
        }
        let count = max(1, wins + trades + losses)
        var certain = true, forcedLoss = flags == 0
        var score = turns > 2 ? sum : 0
        func search(_ result: JunqiBattle?) -> Int {
            var position = view.pieces
            JunqiBattle.apply(result, from: p, to: t, on: &position)
            let army = owner.map { armies[$0].after(result, attacking: t, with: rank) }
            let response = reply(on: position, conditioned: army, owner: owner, destination: t)
            if !response.mobile {
                forcedLoss = false
                return Self.victory
            }
            certain = false
            if response.loss == Self.victory { return -Self.victory }
            forcedLoss = false
            if response.stranded { return Self.victory - 2 * response.loss }
            if response.loss > 0 { return -max(response.loss, response.flagRisk) }
            if turns <= 2 { return -response.flagRisk }
            let before = distance(p, goals)
            var value = -response.damage - response.exposure
            if result == .bothRemoved || result == .defenderWins { return value - 30 * before }
            let after = distance(t, goals)
            let follow = board.targets(from: t, for: seat, pieces: position)
            let approach = follow.map { distance($0, goals) }.min() ?? after
            let progress = before - after
            value += 20 * (after - approach) - 30 * after
            if rank == .engineer { value += 90 * progress }
            if board.camps.contains(t) { value += 80 }
            if approach == 0 { value += 2000 }
            if after == 1 { value += 1800 }
            if approach == 1 { value += 200 }
            if progress > 0 { value += rank.strength * 5 }
            if board.headquarters.contains(t) { value -= rank.material }
            return value
        }
        if defenders.isEmpty { score += search(nil) }
        if wins > 0 { score += wins * search(.attackerWins) }
        if trades > 0 { score += trades * search(.bothRemoved) }
        if losses > 0 { score += losses * search(.defenderWins) }
        if certain { return Int.max }
        if forcedLoss { return Int.min + 1 }
        if flags > 0 { return (90_000 + score / count) / 2 }
        if turns <= 2 { return score / count }
        let reverse = view.reversedRecentMove(from: p, to: t) ? 160 : 0
        let repeats = view.repeatedRoute(from: p, to: t) * 140
        return score / count - reverse - repeats - (defenders.isEmpty ? 0 : 80)
    }

    /// Two mobile pieces with independent exits cannot both be stopped
    /// in one move. A shared empty camp can be blocked by occupying it.
    private func independentExits(_ position: [JunqiPiece?], owner: Int, army: HiddenArmy) -> Bool {
        var exits = 0, firstTarget: Int?
        var independent = false
        var probe = position
        for p in (owner == partner ? allies : rivals) where position[p]?.owner == owner {
            let options = army.options[p]
            guard options.allSatisfy(\.mobile) else { continue }
            probe[p] = JunqiPiece(owner: owner, rank: .platoon)
            let targets = board.targets(from: p, for: owner, pieces: probe)
            guard let first = targets.first else { continue }
            exits += 1
            if firstTarget == nil { firstTarget = first }
            if targets.count > 1 || firstTarget != first || !board.camps.contains(first) { independent = true }
            if exits >= 2 && independent { return true }
        }
        return false
    }

    /// A bent railway requires an ordinary first step, so a piece with
    /// no ordinary exit has no engineer exit either.
    private func blocked(_ position: [JunqiPiece?], owner: Int, army: HiddenArmy) -> Int {
        var exits = [Int]()
        var probe = position
        for p in (owner == partner ? allies : rivals) where position[p]?.owner == owner {
            let options = army.options[p]
            guard options.contains(where: \.mobile) else { continue }
            probe[p] = JunqiPiece(owner: owner, rank: .platoon)
            guard !board.targets(from: p, for: owner, pieces: probe).isEmpty else { continue }
            if !options.contains(.mine) { return 0 }
            exits.append(p)
        }
        return exits.isEmpty ? Self.victory : army.blockadeValue(at: exits, victory: Self.victory)
    }

    /// Conditional on a headquarters being one of two flag candidates,
    /// its flag has the same weight as all possible decoys together.
    private struct Outcomes {
        var counts = [JunqiBattle?: Int]()
        let flagWeight, total: Int

        init(attackers: Int, victims: [JunqiRank]) {
            flagWeight = victims.contains(.flag) ? max(1, victims.count - 1) : 1
            total = attackers * (max(1, victims.count) + flagWeight - 1)
        }

        mutating func add(_ result: JunqiBattle?) {
            counts[result, default: 0] += result == .flagCaptured ? flagWeight : 1
        }
    }

    /// Even if we have no next move, our partner can still win on the
    /// preceding turn by leaving the fourth player without a legal move.
    private func partnerBlockade(_ position: [JunqiPiece?], fourth: Int, later: HiddenArmy,
                                 opponent: HiddenArmy, movedTo: Int, movers: [JunqiRank]) -> Int {
        guard !independentExits(position, owner: fourth, army: later) else { return 0 }
        var best = 0
        var probe = position
        for p in allies where position[p]?.owner == partner {
            let ranks = armies[partner].options[p]
            guard ranks.contains(where: \.mobile) else { continue }
            probe[p] = JunqiPiece(owner: partner, rank: .platoon)
            let ordinary = board.targets(from: p, for: partner, pieces: probe)
            var targets = ordinary
            if ranks.contains(.engineer) {
                probe[p] = JunqiPiece(owner: partner, rank: .engineer)
                targets = board.targets(from: p, for: partner, pieces: probe)
            }
            for t in targets {
                let detour = !ordinary.contains(t)
                // A surviving next-seat piece has moved away from its
                // original slot. Never use the old occupant's rank there.
                let victims: [JunqiRank]
                if position[t]?.owner == fourth { victims = later.options[t] }
                else if position[t]?.owner == next { victims = t == movedTo ? movers : opponent.options[t] }
                else { victims = [] }
                var outcomes = Outcomes(attackers: ranks.count, victims: victims)
                for rank in ranks where rank.mobile && (!detour || rank == .engineer) {
                    if victims.isEmpty { outcomes.add(nil) }
                    for victim in victims { outcomes.add(.resolve(rank, against: victim)) }
                }
                var value = 0
                for (battle, count) in outcomes.counts {
                    var after = position
                    JunqiBattle.apply(battle, from: p, to: t, on: &after)
                    let win = battle == .flagCaptured ? Self.victory : blocked(after, owner: fourth, army: later)
                    value += count * win
                }
                best = max(best, value / outcomes.total)
                if best == Self.victory { return best }
            }
        }
        return best
    }

    private struct Reply {
        var mobile = false
        var stranded = false
        var loss = 0
        var flagRisk = 0
        var damage = 0
        var exposure = 0
    }

    private func reply(on position: [JunqiPiece?], conditioned: HiddenArmy?, owner defender: Int?,
                       destination: Int) -> Reply {
        var result = Reply()
        let fourth = (seat + 3) % 4
        let later = (defender == fourth ? conditioned : nil) ?? armies[fourth]
        let opponent = (defender == next ? conditioned : nil) ?? armies[next]
        let attackers = laterAttackers.filter { position[$0]?.owner == fourth }
        // A unit in headquarters can never leave. Keep temporary
        // obstructions separate from permanently losing every mobile unit.
        let survived = position[destination]?.owner == seat && !board.headquarters.contains(destination)
        let units = mobileUnits - (survived ? 0 : 1)
        result.stranded = turns >= 4 && units == 0
        let lastUnit = turns >= 4 && units == 1
        let checkAlly = turns > 1 && !independentExits(position, owner: partner, army: armies[partner])
        let extend = result.stranded || !attackers.isEmpty
        // An attacked headquarters was a decoy if play continued.
        func makeDefense() -> TeamDefense {
            let flags = goals.compactMap { t -> (Int, Bool)? in
                guard t != destination, let owner = position[t]?.owner else { return nil }
                let army = owner == fourth ? later : opponent
                guard army.options[t].contains(.flag) else { return nil }
                return (t, army.options[t] == [.flag])
            }
            return TeamDefense(board: board, position: position, partner: partner,
                               army: armies[partner], flags: flags, attackers: attackers, later: later)
        }
        var defense = extend ? makeDefense() : nil
        var probe = position
        for p in rivals {
            guard let owner = position[p]?.owner, owner % 2 != seat % 2,
                  !board.headquarters.contains(p), owner == next || turns >= 4 else { continue }
            let options = (owner == fourth ? later : opponent).options[p]
            guard options.contains(where: { $0.mobile }) else { continue }
            let engineer = options.contains(.engineer)
            probe[p] = JunqiPiece(owner: owner, rank: engineer ? .engineer : .platoon)
            let targets = board.targets(from: p, for: owner, pieces: probe)
            probe[p] = position[p]
            if targets.isEmpty { continue }
            if owner == next { result.mobile = true }
            if turns == 1 { continue }
            var ordinary: [Int]?
            for t in targets {
                let near = distance(t, homes)
                let victim = position[t]
                if near == 0 && owner == next && (victim?.owner == seat || armies[partner].options[t] == [.flag]) {
                    // Headquarters have direct roads only. A mobile
                    // attacker needs no particular rank to take the flag.
                    let risk = Self.victory * options.count(where: \.mobile) / options.count
                    result.loss = max(result.loss, risk)
                    if result.loss == Self.victory { return result }
                    continue
                }
                let exposed = lastUnit && victim?.owner == seat && victim?.rank?.mobile == true
                    && !board.headquarters.contains(t)
                let check = owner == next && (checkAlly || extend || exposed)
                if !check && near > 2 && (victim == nil || (owner != next && t != destination)) { continue }
                if engineer && ordinary == nil {
                    probe[p] = JunqiPiece(owner: owner, rank: .platoon)
                    ordinary = board.targets(from: p, for: owner, pieces: probe)
                }
                let detour = ordinary?.contains(t) == false
                let victims = victim?.rank.map { [$0] } ?? armies[partner].options[t]
                var damage = 0
                var outcomes = Outcomes(attackers: options.count, victims: victims)
                for attacker in options where attacker.mobile && (!detour || attacker == .engineer) {
                    let threat = near == 1 ? 3000 : (near == 2 ? 400 : 0)
                    if victims.isEmpty {
                        damage += threat
                        if check { outcomes.add(nil) }
                    }
                    for rank in victims {
                        let battle = JunqiBattle.resolve(attacker, against: rank)
                        if check { outcomes.add(battle) }
                        switch battle {
                        case .flagCaptured: break // Evaluated by headquarters below.
                        case .attackerWins: damage += rank.material + threat
                        case .bothRemoved: damage += max(0, rank.material - attacker.material / 2)
                        case .defenderWins: break
                        }
                    }
                }
                if check {
                    // Include unsupported routes in the denominator as
                    // misses. Only a legal defeat in every branch is forced.
                    var loss = 0
                    for (outcome, count) in outcomes.counts {
                        if outcome == .flagCaptured { loss += count * Self.victory; continue }
                        var after = position
                        JunqiBattle.apply(outcome, from: p, to: t, on: &after)
                        let stranded = result.stranded || (exposed && after[t]?.owner != seat)
                        let risk: Int
                        if stranded || !attackers.isEmpty {
                            if defense == nil { defense = makeDefense() }
                            var cover = defense?.coverage(on: after, mustWin: stranded) ?? 0
                            if stranded && cover < Self.victory {
                                let movers = options.filter { rank in
                                    rank.mobile && (!detour || rank == .engineer) &&
                                        (victims.isEmpty || victims.contains { JunqiBattle.resolve(rank, against: $0) == outcome })
                                }
                                let blockade = partnerBlockade(after, fourth: fourth, later: later,
                                                               opponent: opponent, movedTo: t, movers: movers)
                                cover = max(cover, blockade)
                            }
                            risk = Self.victory - cover
                        } else {
                            risk = checkAlly ? blocked(after, owner: partner, army: armies[partner]) : 0
                        }
                        loss += risk * count
                    }
                    let chance = loss / outcomes.total
                    result.loss = max(result.loss, chance)
                    if result.loss == Self.victory { return result }
                }
                // The flag must be in one of two headquarters. Conditional
                // on that, the decoy has many possible ranks.
                let risk: Int
                if near == 0 {
                    let share = victims == [.flag] ? 1 : 2
                    risk = (owner == next ? 96_000 : 5000) * options.count(where: { $0.mobile }) / options.count / share
                } else {
                    risk = damage / max(1, victims.count) / options.count
                }
                if owner == next && near == 0 { result.flagRisk = max(result.flagRisk, risk) }
                if owner == next { result.damage = max(result.damage, risk) }
                if (t == destination && victim?.owner == seat) || (owner != next && near == 0) {
                    result.exposure = max(result.exposure, risk)
                }
            }
            probe[p] = position[p]
        }
        return result
    }
}
