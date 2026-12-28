import BoardKit

/// Search our move and the next reply. Extend through the rotation
/// when flags or legal moves can be lost before our next turn.
struct TeamTactics {
    private static let victory = TeamDefense.full
    private let board: JunqiBoard
    private let view: JunqiView
    private let seat, next, partner, turns: Int
    private let armies: [HiddenArmy]
    private let rivals, allies, goals, homes: [Int]
    private let laterAttackers, partners: [Int]
    private let afterDecoy: [Int: [Int]]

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
        let team = (seat + 2) % 4
        let support = allies.filter { view.pieces[$0]?.owner == team }
        // Try a guaranteed legal partner move before speculative routes.
        partners = support.filter { armies[team].options[$0].allSatisfy(\.mobile) }
            + support.filter { !armies[team].options[$0].allSatisfy(\.mobile) }
        goals = rivals.filter(flag)
        homes = allies.filter(flag)

        // Both players may attack the partner's two possible headquarters.
        // A non-winning attack identifies the other one as the flag, even
        // when the decoy survives. Only that reply gets this information.
        let fourth = (seat + 3) % 4
        let candidates = homes.filter { view.pieces[$0]?.owner == team }
        let known = homes.filter { view.pieces[$0]?.rank == .flag || armies[team].options[$0] == [.flag] }
        let potential = turns < 4 ? [] : rivals.filter {
            view.pieces[$0]?.owner == fourth && armies[fourth].options[$0].allSatisfy(\.mobile)
        }
        func attacking(_ flags: [Int]) -> [Int] {
            // Headquarters have only direct roads.
            potential.filter { p in
                view.board.exits(from: p, for: fourth, pieces: view.pieces).contains(where: flags.contains)
            }
        }
        laterAttackers = attacking(known)
        var revealed = [Int: [Int]]()
        if candidates.count == 2 {
            for decoy in candidates {
                let threats = attacking(known + candidates.filter { $0 != decoy })
                if threats != laterAttackers { revealed[decoy] = threats }
            }
        }
        afterDecoy = revealed
    }

    struct Candidate {
        let from, to: Int
        let rank: JunqiRank
        var score: Int
        var deferred: Bool
        var move: JunqiMove { .move(from: from, to: to) }
    }

    private enum Depth { case safety, rotation }

    /// Check every candidate before expanding partner moves separately
    /// for each enemy reply. Most positions need no further work.
    func safetyPass(budget: PracticeBudget) -> [Candidate] {
        var candidates = [Candidate]()
        for p in allies where view.pieces[p]?.owner == seat {
            guard let rank = view.pieces[p]?.rank else { continue }
            for t in view.targets(from: p) {
                if budget.shouldStop {
                    if candidates.isEmpty {
                        candidates.append(Candidate(from: p, to: t, rank: rank, score: Int.min, deferred: false))
                    }
                    return candidates
                }
                var deferred = false
                let score = evaluate(p, t, rank, best: Int.min, budget: budget, depth: .safety, deferred: &deferred)
                candidates.append(Candidate(from: p, to: t, rank: rank, score: score, deferred: deferred))
                if score == Int.max { return candidates }
            }
        }
        return candidates
    }

    func choose(budget: PracticeBudget) -> JunqiMove? {
        refine(safetyPass(budget: budget), budget: budget)
    }

    /// Keep the previous score until a complete rotation is available.
    /// Only fully evaluated moves can set the pruning threshold.
    func refine(_ initial: [Candidate], budget: PracticeBudget) -> JunqiMove? {
        var choices = initial
        var best = choices.lazy.filter { !$0.deferred }.map(\.score).max() ?? Int.min
        if best != Int.max {
            let pending = choices.indices.filter { choices[$0].deferred }
                .sorted { choices[$0].score > choices[$1].score }
            for i in pending {
                if budget.shouldStop { break }
                let candidate = choices[i]
                var deferred = false
                let value = evaluate(candidate.from, candidate.to, candidate.rank, best: best, budget: budget,
                                     depth: .rotation, deferred: &deferred)
                if budget.shouldStop { break }
                choices[i].score = value
                best = max(best, value)
            }
        }
        return Task.isCancelled ? nil : choices.max { $0.score < $1.score }?.move
    }

    private func distance(_ p: Int, _ targets: [Int]) -> Int {
        let w = board.columns
        return targets.map { abs(p / w - $0 / w) + abs(p % w - $0 % w) }.min() ?? 20
    }

    private func evaluate(_ p: Int, _ t: Int, _ rank: JunqiRank, best: Int, budget: PracticeBudget,
                          depth: Depth, deferred: inout Bool) -> Int {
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
            let response = reply(on: position, conditioned: army, owner: owner, destination: t,
                                 best: defenders.isEmpty ? best : Int.min, budget: budget, depth: depth)
            if response.deferred { deferred = true }
            if !response.mobile {
                forcedLoss = false
                return Self.victory
            }
            certain = false
            if response.loss == Self.victory { return -Self.victory }
            forcedLoss = false
            // With no possible return, survival means a partner win.
            if response.mustWin { return Self.victory - 2 * response.loss }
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
        for p in (owner == partner ? allies : rivals) where position[p]?.owner == owner {
            let options = army.options[p]
            guard options.allSatisfy(\.mobile) else { continue }
            let targets = board.exits(from: p, for: owner, pieces: position)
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
        for p in (owner == partner ? allies : rivals) where position[p]?.owner == owner {
            let options = army.options[p]
            guard options.contains(where: \.mobile) else { continue }
            guard !board.exits(from: p, for: owner, pieces: position).isEmpty else { continue }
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

        init(ranks: [JunqiRank], detour: Bool, victims: [JunqiRank]) {
            self.init(attackers: ranks.count, victims: victims)
            for rank in ranks where rank.mobile && (!detour || rank == .engineer) {
                if victims.isEmpty { add(nil) }
                for victim in victims { add(.resolve(rank, against: victim)) }
            }
        }

        func movers(for result: JunqiBattle?, ranks: [JunqiRank], detour: Bool,
                    victims: [JunqiRank]) -> [JunqiRank] {
            ranks.filter { rank in
                rank.mobile && (!detour || rank == .engineer) &&
                    (victims.isEmpty || victims.contains { JunqiBattle.resolve(rank, against: $0) == result })
            }
        }
    }

    /// The fourth player wins by taking a known flag or by leaving us
    /// without a legal move. If they have no move, our partner won first.
    private func fourthRisk(_ position: [JunqiPiece?], origins: [Int], fourth: Int,
                            later: HiddenArmy, attackers: [Int], movedTo: Int, movers: [JunqiRank]) -> Int {
        if attackers.contains(where: { position[$0]?.owner == fourth }) { return Self.victory }
        let mobility = TeamMobility(board: board, position: position, seat: seat, origins: origins)
        if mobility.secure { return 0 }
        var risk = 0
        var probe = position
        for p in rivals where position[p]?.owner == fourth && !board.headquarters.contains(p) {
            guard mobility.canThreaten(from: p, board: board) else { continue }
            let ranks = later.options[p]
            guard ranks.contains(where: \.mobile) else { continue }
            let engineer = mobility.engineerThreat && ranks.contains(.engineer)
            probe[p] = JunqiPiece(owner: fourth, rank: engineer ? .engineer : .platoon)
            let targets = board.targets(from: p, for: fourth, pieces: probe)
            var ordinary: [Int]?
            for t in targets where mobility.needsCheck(at: t) {
                if engineer && ordinary == nil {
                    probe[p] = JunqiPiece(owner: fourth, rank: .platoon)
                    ordinary = board.targets(from: p, for: fourth, pieces: probe)
                }
                let detour = ordinary?.contains(t) == false
                let victims: [JunqiRank]
                if let rank = position[t]?.rank { victims = [rank] }
                else if position[t]?.owner == partner { victims = t == movedTo ? movers : armies[partner].options[t] }
                else { victims = [] }
                let outcomes = Outcomes(ranks: ranks, detour: detour, victims: victims)
                var loss = 0
                for (battle, count) in outcomes.counts {
                    var after = position
                    JunqiBattle.apply(battle, from: p, to: t, on: &after)
                    if battle == .flagCaptured || !view.canPlay(seat, on: after) { loss += count }
                }
                risk = max(risk, loss * Self.victory / outcomes.total)
                if risk == Self.victory { return risk }
            }
            probe[p] = position[p]
        }
        return risk
    }

    /// Select one partner action, accounting for any uncertain ranks
    /// needed to reach the destination, survive combat or win first.
    private func partnerSurvival(_ position: [JunqiPiece?], origins: [Int], fourth: Int, later: HiddenArmy,
                                 opponent: HiddenArmy, attackers: [Int], movedTo: Int, movers: [JunqiRank],
                                 preferred: inout (from: Int, to: Int)?, budget: PracticeBudget) -> Int {
        var best = 0
        var probe = position
        // Try the last successful defense first. Recheck its route and
        // every outcome against this reply before relying on it.
        var order = partners
        if let preferred, let i = order.firstIndex(of: preferred.from) { order.swapAt(0, i) }
        for p in order where position[p]?.owner == partner {
            if budget.shouldStop { break }
            let ranks = armies[partner].options[p]
            guard ranks.contains(where: \.mobile) else { continue }
            probe[p] = JunqiPiece(owner: partner, rank: .platoon)
            let ordinary = board.targets(from: p, for: partner, pieces: probe)
            var targets = ordinary
            if ranks.contains(.engineer) {
                probe[p] = JunqiPiece(owner: partner, rank: .engineer)
                targets = board.targets(from: p, for: partner, pieces: probe)
            }
            targets = targets.filter { position[$0] == nil } + targets.filter { position[$0] != nil }
            if let preferred, preferred.from == p, let i = targets.firstIndex(of: preferred.to) {
                targets.swapAt(0, i)
            }
            for t in targets {
                let detour = !ordinary.contains(t)
                let available = ranks.count { detour ? $0 == .engineer : $0.mobile }
                guard available * Self.victory > best * ranks.count else { continue }
                // A surviving next-seat piece has moved away from its
                // original slot. Never use the old occupant's rank there.
                let victims: [JunqiRank]
                if position[t]?.owner == fourth { victims = later.options[t] }
                else if position[t]?.owner == next { victims = t == movedTo ? movers : opponent.options[t] }
                else { victims = [] }
                let outcomes = Outcomes(ranks: ranks, detour: detour, victims: victims)
                var value = 0
                for (battle, count) in outcomes.counts {
                    if battle == .flagCaptured { value += count * Self.victory; continue }
                    var after = position
                    JunqiBattle.apply(battle, from: p, to: t, on: &after)
                    let survivors = after[t]?.owner == partner
                        ? outcomes.movers(for: battle, ranks: ranks, detour: detour, victims: victims) : []
                    let risk = fourthRisk(after, origins: origins, fourth: fourth, later: later,
                                          attackers: attackers, movedTo: t, movers: survivors)
                    value += count * (Self.victory - risk)
                }
                best = max(best, value / outcomes.total)
                if best == Self.victory {
                    preferred = (p, t)
                    return best
                }
            }
            probe[p] = position[p]
        }
        return best
    }

    private struct Reply {
        var mobile = false
        var deferred = false
        var mustWin = false
        var loss = 0
        var flagRisk = 0
        var damage = 0
        var exposure = 0
    }

    private func reply(on position: [JunqiPiece?], conditioned: HiddenArmy?, owner defender: Int?,
                       destination: Int, best: Int, budget: PracticeBudget, depth: Depth) -> Reply {
        var result = Reply()
        let fourth = (seat + 3) % 4
        let later = (defender == fourth ? conditioned : nil) ?? armies[fourth]
        let opponent = (defender == next ? conditioned : nil) ?? armies[next]
        let attackers = laterAttackers.filter { position[$0]?.owner == fourth }
        // A moved piece may now occupy a square outside our original list.
        let origins = allies.filter { position[$0]?.owner == seat } + [destination]
        let mobility = TeamMobility(board: board, position: position, seat: seat, origins: origins)
        let vulnerable = turns >= 4 && mobility.independent < 4
        result.mustWin = vulnerable && !mobility.canRecover
        let checkAlly = turns > 1 && !independentExits(position, owner: partner, army: armies[partner])
        let extend = vulnerable || !attackers.isEmpty
        // An attacked headquarters was a decoy if play continued.
        func makeDefense(_ threats: [Int]) -> TeamDefense {
            let flags = goals.compactMap { t -> (Int, Bool)? in
                guard t != destination, let owner = position[t]?.owner else { return nil }
                let army = owner == fourth ? later : opponent
                guard army.options[t].contains(.flag) else { return nil }
                return (t, army.options[t] == [.flag])
            }
            return TeamDefense(board: board, position: position, partner: partner,
                               army: armies[partner], flags: flags, attackers: threats, later: later)
        }
        let defense = extend ? makeDefense(attackers) : nil
        // During the safety pass estimate whether the fourth player already
        // has a winning capture, before any possible partner intervention.
        var preferred: (from: Int, to: Int)?
        var exposed = 0
        if depth == .safety && vulnerable && mobility.canPlay {
            let direct = fourthRisk(position, origins: origins, fourth: fourth, later: later,
                                    attackers: [], movedTo: -1, movers: [])
            if direct > 0 {
                // Check partner interceptions once on this board. The full
                // search rechecks them after each intervening reply.
                let survival = partnerSurvival(position, origins: origins, fourth: fourth, later: later,
                                               opponent: opponent, attackers: attackers, movedTo: -1,
                                               movers: [], preferred: &preferred, budget: budget)
                exposed = min(direct, Self.victory - survival)
            }
        }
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
                let revealed = near == 0 && owner == next
                    ? afterDecoy[t]?.filter { position[$0]?.owner == fourth } : nil
                let check = owner == next && (checkAlly || extend || revealed != nil)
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
                    let threats = revealed ?? attackers
                    let cover = revealed.map(makeDefense) ?? defense
                    var loss = 0
                    for (outcome, count) in outcomes.counts {
                        if outcome == .flagCaptured { loss += count * Self.victory; continue }
                        var after = position
                        JunqiBattle.apply(outcome, from: p, to: t, on: &after)
                        let risk: Int
                        let mobility = vulnerable ? TeamMobility(board: board, position: after, seat: seat,
                                                                 origins: origins) : nil
                        if let mobility, mobility.independent < 3 {
                            if !mobility.canRecover && independentExits(after, owner: fourth, army: later) {
                                // Even a blockade cannot stop the fourth player.
                                risk = Self.victory - (cover?.coverage(on: after, mustWin: true) ?? 0)
                            } else if depth == .safety {
                                result.deferred = true
                                // A projected fourth-seat attack can still be
                                // stopped. Reserve forced losses for proofs.
                                let estimate: Int
                                if !mobility.canPlay || !threats.isEmpty {
                                    estimate = Self.victory - (cover?.coverage(on: after, mustWin: !mobility.canPlay) ?? 0)
                                } else {
                                    estimate = checkAlly ? blocked(after, owner: partner, army: armies[partner]) : 0
                                }
                                risk = min(Self.victory - 1, max(estimate, mobility.canPlay ? exposed : 0))
                            } else {
                                if budget.shouldStop { return result }
                                let movers = outcomes.movers(for: outcome, ranks: options, detour: detour, victims: victims)
                                let survival = partnerSurvival(after, origins: origins, fourth: fourth, later: later,
                                                               opponent: opponent, attackers: threats, movedTo: t,
                                                               movers: movers, preferred: &preferred, budget: budget)
                                risk = Self.victory - survival
                            }
                        } else if !threats.isEmpty, let cover {
                            risk = Self.victory - cover.coverage(on: after, mustWin: false)
                        } else {
                            risk = checkAlly ? blocked(after, owner: partner, army: armies[partner]) : 0
                        }
                        loss += risk * count
                    }
                    let chance = loss / outcomes.total
                    result.loss = max(result.loss, chance)
                    // On a quiet move, a positive loss estimate bounds
                    // the score even before route penalties.
                    if result.loss == Self.victory { return result }
                    if !result.mustWin && result.loss > 0 && -result.loss < best { return result }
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
