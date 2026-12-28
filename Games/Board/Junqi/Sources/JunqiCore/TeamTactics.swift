import BoardKit

/// Search our action and the next player's reply. For a direct flag
/// attack by the fourth seat, also check the partner's intervening turn.
struct TeamTactics {
    private static let victory = 100_000
    private let board: JunqiBoard
    private let view: JunqiView
    private let seat, next, partner, turns: Int
    private let armies: [HiddenArmy]
    private let rivals, allies, goals, homes: [Int]
    private let laterAttackers: [Int]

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
            if response.loss == .forced { return -Self.victory }
            forcedLoss = false
            if response.loss == .possible { return -Self.victory }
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

    /// Two distinct mobile units with independent exits cannot both
    /// be blocked in one reply. Otherwise check each projected outcome,
    /// allowing any supported rank to demonstrate an escape.
    private func partnerCanMove(_ position: [JunqiPiece?], requireIndependent: Bool) -> Bool {
        var exits = 0, firstTarget: Int?
        var independent = false
        var probe = position
        for p in allies where position[p]?.owner == partner {
            let options = armies[partner].options[p]
            if requireIndependent && !options.allSatisfy(\.mobile) { continue }
            guard options.contains(where: { $0.mobile }) else { continue }
            let engineer = requireIndependent ? options.allSatisfy { $0 == .engineer } : options.contains(.engineer)
            probe[p] = JunqiPiece(owner: partner, rank: engineer ? .engineer : .platoon)
            let targets = board.targets(from: p, for: partner, pieces: probe)
            guard let first = targets.first else { continue }
            if !requireIndependent { return true }
            exits += 1
            if firstTarget == nil { firstTarget = first }
            if targets.count > 1 || firstTarget != first || !board.camps.contains(first) { independent = true }
            if exits >= 2 && independent { return true }
        }
        return false
    }

    /// With a direct road to the flag still open the fourth player cannot
    /// be immobilized. Our partner must take a flag first or remove the
    /// attacker. Grant every defense consistent with the projected ranks.
    private func flagDefense(_ position: [JunqiPiece?], attackers: [Int], later: HiddenArmy,
                             counterFlags: [Int], preferred: Int?) -> Int? {
        var probe = position
        func covers(_ p: Int) -> Bool {
            guard position[p]?.owner == partner else { return false }
            let options = armies[partner].options[p]
            guard options.contains(where: \.mobile) else { return false }
            probe[p] = JunqiPiece(owner: partner, rank: .platoon)
            let ordinary = board.targets(from: p, for: partner, pieces: probe)
            if counterFlags.contains(where: ordinary.contains) { return true }

            guard attackers.count == 1 else { return false }
            let target = attackers[0]
            // Only an engineer can use a route that bends along a railway.
            let candidates: [JunqiRank]
            if ordinary.contains(target) {
                candidates = options
            } else {
                guard options.contains(.engineer) else { return false }
                probe[p] = JunqiPiece(owner: partner, rank: .engineer)
                guard board.targets(from: p, for: partner, pieces: probe).contains(target) else { return false }
                candidates = [.engineer]
            }
            return candidates.contains(where: { attacker in
                attacker.mobile && later.options[target].contains {
                    JunqiBattle.resolve(attacker, against: $0) != .defenderWins
                }
            })
        }
        // Most replies leave the same defense available. Try its origin
        // first, rechecking the piece, route and battle on this board.
        if let preferred, covers(preferred) { return preferred }
        return allies.first(where: covers)
    }

    private struct Reply {
        enum Loss { case none, possible, forced }
        var mobile = false
        var loss = Loss.none
        var flagRisk = 0
        var damage = 0
        var exposure = 0
    }

    private func reply(on position: [JunqiPiece?], conditioned: HiddenArmy?, owner defender: Int?,
                       destination: Int) -> Reply {
        var result = Reply()
        let fourth = (seat + 3) % 4
        let later = (defender == fourth ? conditioned : nil) ?? armies[fourth]
        let attackers = laterAttackers.filter { position[$0]?.owner == fourth }
        // If play continued after we attacked a headquarters, it was
        // a decoy. Our partner cannot win by taking it again.
        let counterFlags = attackers.isEmpty ? [] : goals.filter { $0 != destination }
        let checkAlly = turns > 1 && (!attackers.isEmpty || !partnerCanMove(position, requireIndependent: true))
        var preferred: Int?
        var probe = position
        for p in rivals {
            guard let owner = position[p]?.owner, owner % 2 != seat % 2,
                  !board.headquarters.contains(p), owner == next || turns >= 4 else { continue }
            let options = (owner == defender ? conditioned : nil)?.options[p] ?? armies[owner].options[p]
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
                    if options.allSatisfy(\.mobile) {
                        result.loss = .forced
                        return result
                    }
                    result.loss = .possible
                    continue
                }
                let check = checkAlly && owner == next
                if !check && near > 2 && (victim == nil || (owner != next && t != destination)) { continue }
                if engineer && ordinary == nil {
                    probe[p] = JunqiPiece(owner: owner, rank: .platoon)
                    ordinary = board.targets(from: p, for: owner, pieces: probe)
                }
                let detour = ordinary?.contains(t) == false
                let victims = victim?.rank.map { [$0] } ?? armies[partner].options[t]
                var damage = 0
                var outcomes = Set<JunqiBattle?>()
                if check && victim == nil { outcomes.insert(nil) }
                for attacker in options where attacker.mobile && (!detour || attacker == .engineer) {
                    let threat = near == 1 ? 3000 : (near == 2 ? 400 : 0)
                    if victims.isEmpty { damage += threat }
                    for rank in victims {
                        let battle = JunqiBattle.resolve(attacker, against: rank)
                        if check { outcomes.insert(battle) }
                        switch battle {
                        case .flagCaptured: break // Evaluated by headquarters below.
                        case .attackerWins: damage += rank.material + threat
                        case .bothRemoved: damage += max(0, rank.material - attacker.material / 2)
                        case .defenderWins: break
                        }
                    }
                }
                if check {
                    // A single losing rank is a risk. Only a universally
                    // legal reply with no surviving outcome proves defeat.
                    var forced = !outcomes.isEmpty && options.allSatisfy { $0.mobile && (!detour || $0 == .engineer) }
                    for outcome in outcomes where outcome != .flagCaptured {
                        var after = position
                        JunqiBattle.apply(outcome, from: p, to: t, on: &after)
                        let escapes: Bool
                        if attackers.isEmpty {
                            escapes = partnerCanMove(after, requireIndependent: false)
                        } else {
                            preferred = flagDefense(after, attackers: attackers, later: later,
                                                    counterFlags: counterFlags, preferred: preferred)
                            escapes = preferred != nil
                        }
                        if escapes { forced = false } else { result.loss = .possible }
                    }
                    if forced {
                        result.loss = .forced
                        return result
                    }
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
