import BoardKit

extension JunqiView {
    private var reducedArmies: Bool {
        let remaining = pieces.reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        return remaining <= (seatCount == 4 ? 84 : 38)
    }

    /// Search eligibility for the computer opponent, as seen by the human.
    /// A possible early retry belongs to the acting player alone.
    public func canUseSearchBudget(at level: BoardDifficulty) -> Bool {
        guard !deploying, result == nil else { return false }
        switch level {
        case .easy, .medium: return false
        case .ultimate: return true
        case .hard: return variant == .open
        case .expert:
            switch variant {
            case .open: return true
            case .flip: return false
            case .teamOpen, .teamHidden: return reducedArmies
            case .hidden: return reducedArmies || (turn != viewer && hasRepeatableQuietRoute)
            }
        }
    }

    /// Evaluate only the same projection delivered to a human player.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> JunqiMove? {
        guard let seat = viewer, seat == turn else { return nil }
        if deploying { return .deploy(board.deployment(for: seat)) }

        if difficulty == .ultimate {
            if variant == .open || variant == .flip {
                var search = JunqiTactics(view: self)
                return search.choose(for: seat)
            }
            return coveredMove(for: seat)
        }

        if variant == .open, difficulty == .hard || difficulty == .expert {
            var search = JunqiTactics(view: self, depthLimit: difficulty == .hard ? 1 : 2)
            return search.choose(for: seat)
        }
        if difficulty == .expert, variant == .hidden || seatCount == 4 {
            // Count occupied squares only. As the board thins, use the
            // public-information reply search on the remaining armies.
            if reducedArmies { return coveredMove(for: seat) }

            // Quiet cycles can keep both armies above the threshold until
            // the turn limit. Ask the reply search to reconsider a repeated
            // route, leaving it available when it is the only safe defense.
            if variant == .hidden {
                let move = positionalMove(difficulty: .expert)
                if case let .move(from, to) = move, pieces[to] == nil,
                   repeatedRoute(from: from, to: to) > 0 {
                    return coveredMove(for: seat)
                }
                return move
            }
        }
        return positionalMove(difficulty: difficulty)
    }

    // Also the static fallback for searches. Never re-enter the dispatcher.
    func positionalMove(difficulty: BoardDifficulty) -> JunqiMove? {
        guard let seat = viewer, seat == turn else { return nil }
        let geometry = board
        let advanced = difficulty == .hard || difficulty == .expert
        let expert = difficulty == .expert
        var goals = geometry.points.filter { point in
            guard let owner = pieces[point]?.owner else { return false }
            return owner % 2 != seat % 2 && pieces[point]?.rank == .flag
        }
        var certainFlags = Set<Int>()
        let partner = (seat + 2) % 4
        var partnerFlags = [Int]()
        if advanced && variant != .flip && variant != .open {
            let locations = flagCandidates()
            // A failed attack on one headquarters can identify the partner's
            // flag even though Team Hidden still masks its rank.
            if seatCount == 4 && locations[partner].count == 1 {
                partnerFlags = locations[partner]
            }
            goals = []
            for owner in locations.indices where owner % 2 != seat % 2 {
                goals += locations[owner]
                if locations[owner].count == 1 { certainFlags.insert(locations[owner][0]) }
            }
        } else if goals.isEmpty {
            goals = geometry.points.filter { point in
                guard let owner = pieces[point]?.owner else { return false }
                return owner % 2 != seat % 2 && geometry.headquarters.contains(point)
            }
        }
        func distance(_ point: Int) -> Int {
            let w = geometry.columns
            return goals.map { abs($0 / w - point / w) + abs($0 % w - point % w) }.min() ?? 0
        }

        // Only exposed enemy pieces have a known range and strength. Never
        // reconstruct hidden ranks from the host's deployment or deck.
        var threats: [Int: [JunqiRank]] = [:]
        let flipMedium = variant == .flip && difficulty == .medium
        var flagAttackers = Set<Int>()
        var intruders = Set<Int>()
        if difficulty != .easy {
            for start in geometry.points {
                guard let owner = pieces[start]?.owner, seat % 2 != owner % 2,
                      let rank = pieces[start]?.rank else { continue }
                for target in geometry.targets(from: start, for: owner, pieces: pieces) {
                    threats[target, default: []].append(rank)
                    if pieces[target]?.rank == .flag { flagAttackers.insert(start) }
                }
            }

            // A covered piece next to our flag may be able to take it.
            let ownFlags = geometry.points.filter {
                (pieces[$0]?.rank == .flag && pieces[$0]?.owner.map { $0 % 2 == seat % 2 } == true)
                    || partnerFlags.contains($0)
            }
            // Flip Medium has the exact attacks above. A revealed neighbor
            // locked in headquarters cannot attack, and a face-down piece
            // must be revealed before it can move.
            if !flipMedium {
                for link in geometry.links {
                    if ownFlags.contains(link.from) { flagAttackers.insert(link.to) }
                    if ownFlags.contains(link.to) { flagAttackers.insert(link.from) }
                }
            }
            if advanced && !ownFlags.isEmpty {
                // Project a possible direct attack by any covered unit using
                // ordinary movement. Its actual rank remains unknown.
                for point in geometry.points {
                    guard let owner = pieces[point]?.owner, owner % 2 != seat % 2 else { continue }
                    var visible = pieces
                    if visible[point]?.rank == nil {
                        visible[point] = JunqiPiece(owner: owner, rank: .platoon)
                    }
                    let attacks = geometry.targets(from: point, for: owner, pieces: visible)
                    if attacks.contains(where: ownFlags.contains) { intruders.insert(point) }
                }
            }
        }
        // Only Hidden practice uses this guard. Expert and Ultimate have
        // their own reply searches, including their static fallbacks.
        let safety = variant == .hidden && (difficulty == .medium || difficulty == .hard)
            ? HiddenDuel(view: self, seat: seat) : nil
        // Headquarters have only direct roads. A trade stops a lone attacker.
        // In team games the partner acts before the other rival, so only
        // the next seat can force an immediate flag defense.
        let teamDefense = seatCount == 4 && difficulty == .hard
            && moveCount + 1 < seatCount * JunqiGame.movesPerSeat
        let immediate = teamDefense ? intruders.filter { pieces[$0]?.owner == (seat + 1) % seatCount } : intruders
        var flagThreat: (point: Int, ranks: [JunqiRank])?
        if advanced, variant == .hidden || variant == .open || teamDefense,
           immediate.count == 1, let point = immediate.first {
            let ranks = pieces[point]?.rank.map { [$0] } ?? safety?.ranks(at: point) ?? possibleRanks()[point]
            if !ranks.isEmpty && ranks.allSatisfy(\.mobile) { flagThreat = (point, ranks) }
        }
        // In Team Open we can avoid blocking the visible partner's advance.
        var partnerMoves = Set<Int>()
        if expert && variant == .teamOpen {
            for origin in geometry.points where pieces[origin]?.owner == partner {
                guard let rank = pieces[origin]?.rank, rank == .engineer || rank.strength >= 7 else { continue }
                let moves = geometry.targets(from: origin, for: partner, pieces: pieces)
                partnerMoves.formUnion(moves.filter { distance($0) < distance(origin) })
            }
        }
        let exposedFlag = advanced && variant == .flip && pieces.contains(JunqiPiece(owner: seat, rank: .flag))
        let defendFlipFlag = flipMedium && !flagAttackers.isEmpty && moveCount + 1 < seatCount * JunqiGame.movesPerSeat
        // In a hidden duel, give Hard a few turns to reposition. Then phase
        // out the bonus over ten quiet plies, even if it finds new routes.
        let quiet = variant == .hidden && difficulty == .hard ? quietMoveCount : 0
        let maneuverBonus = max(0, 60 - 6 * max(0, quiet - 3))
        var best: JunqiMove?
        var bestDefendsFlag = false
        var bestLoses = false
        var score = Int.min
        if let point = revealPoint(for: seat, difficulty: difficulty, distance: distance) {
            best = .flip(point)
            // Revealing a card cannot block an already legal attack.
            bestLoses = defendFlipFlag
            score = expert ? 5 : (difficulty == .medium ? 50 : 56)
        }
        for start in geometry.points where pieces[start]?.owner == seat {
            guard let rank = pieces[start]?.rank else { continue }
            let before = distance(start)
            for target in targets(from: start) {
                if certainFlags.contains(target) { return .move(from: start, to: target) }
                let after = distance(target)
                let opponent = pieces[target]
                let progress = before - after
                if difficulty == .easy {
                    // Easy likes nearby captures and advances when no attack is available.
                    let value: Int
                    if opponent?.rank == .flag {
                        value = 1000
                    } else if let opponent {
                        // In Open both armies are visible. Prefer surviving a
                        // battle over an exchange or a known losing attack.
                        let safe = variant != .open || opponent.rank.map {
                            JunqiBattle.resolve(rank, against: $0) == .attackerWins
                        } == true
                        value = (safe ? 70 : 0) - abs(progress)
                    } else {
                        value = progress
                    }
                    if value > score {
                        best = .move(from: start, to: target)
                        score = value
                    }
                    continue
                }

                var value = 3 * progress - after
                let battle = opponent?.rank.map { JunqiBattle.resolve(rank, against: $0) }
                if let enemy = opponent?.rank, let battle {
                    switch battle {
                    case .attackerWins: value += 100 + enemy.strength
                    case .bothRemoved: value += 25 + enemy.strength - rank.strength
                    case .defenderWins: value -= 80
                    case .flagCaptured: value += 1000
                    }
                } else if opponent != nil {
                    let headquarters = geometry.headquarters.contains(target) && (!expert || goals.contains(target))
                    value += coveredAttack(rank, headquarters: headquarters,
                                           progress: progress, distance: after, difficulty: difficulty)
                } else if geometry.headquarters.contains(target) {
                    value -= 40
                }
                let threatened = threats[start]?.contains {
                    JunqiBattle.resolve($0, against: rank) == .attackerWins
                } == true
                if flagAttackers.contains(target), opponent != nil, value > 0 { value += 300 }
                if difficulty == .medium {
                    switch variant {
                    case .flip:
                        if battle == .flagCaptured { return .move(from: start, to: target) }
                        if threatened { value += 70 }
                    case .open:
                        if battle == .attackerWins {
                            if canRecapture(from: start, to: target, rank: rank, seat: seat) {
                                value -= 15 * rank.strength
                            }
                        } else if opponent == nil {
                            // Entry protects a camp and can open a railway behind us.
                            if canRecapture(from: start, to: target, rank: rank, seat: seat) {
                                value -= 45 + 10 * rank.strength
                            }
                            let repeats = repeatedRoute(from: start, to: target, lookback: moveCount)
                            value -= 20 * min(4, repeats)
                        }
                    case .hidden, .teamHidden, .teamOpen:
                        if opponent != nil && geometry.home(for: seat).prefix(10).contains(target) {
                            value += 90
                        }
                        if after == 1 { value += variant == .hidden ? 105 : 80 }
                        if progress > 0 { value += 3 * rank.strength }
                        if variant == .hidden && geometry.camps.contains(target) { value += 8 }
                        if seatCount == 4 && rank == .engineer { value += 20 * progress }
                    }
                }
                if difficulty == .hard {
                    if battle == .flagCaptured { return .move(from: start, to: target) }
                    if intruders.contains(target), battle != .defenderWins { value += 400 }
                    // Reposition instead of walking into an unknown exchange.
                    if opponent == nil, variant == .hidden {
                        let repeats = repeatedRoute(from: start, to: target, lookback: quiet)
                        value += maneuverBonus - 60 * min(4, repeats)
                    } else if opponent == nil && seatCount == 4 {
                        value += 65
                    }
                    if variant == .flip, battle != .defenderWins, battle != .bothRemoved {
                        value += followUp(from: start, to: target, rank: rank, seat: seat) / 2
                    }
                    if seatCount == 4 {
                        // Advance engineers toward enemy headquarters, but
                        // prioritize clearing threats in our own rear ranks.
                        if after <= 2 { value += 100 }
                        if progress > 0 { value += 4 * rank.strength }
                        if rank == .engineer { value += 35 * progress }
                        if opponent != nil && geometry.home(for: seat).prefix(10).contains(target) {
                            value += 100
                        }
                    }
                }
                if advanced {
                    if variant == .hidden, let owner = opponent?.owner {
                        // Only the rear two rows can contain mines. Keep engineers
                        // and bombs for those rows and remove threats in our own rear.
                        let specialist = rank == .engineer || rank == .bomb
                        if opponent?.rank == nil {
                            if geometry.home(for: owner).prefix(10).contains(target) {
                                if !specialist && !geometry.headquarters.contains(target) { value -= 40 }
                            } else if specialist {
                                value -= 30
                            }
                        }
                        if geometry.home(for: seat).prefix(10).contains(target) { value += 80 }
                    }
                    if after == 1 { value += 80 }
                    // In a hidden duel, a high rank can still run into a mine.
                    if progress > 0 && variant != .hidden { value += 3 * rank.strength }
                    // Reward safe stops lightly to discourage shuttling between camps.
                    if geometry.camps.contains(target) { value += 5 }
                    if threatened { value += 42 }
                    if variant == .open, battle == .bothRemoved, let enemy = opponent?.rank {
                        value += 10 * (enemy.strength - rank.strength)
                    }
                    if battle == .attackerWins, let enemy = opponent?.rank {
                        value += enemy.strength * 10 - rank.strength * 3
                        if canRecapture(from: start, to: target, rank: rank, seat: seat) {
                            value -= (variant == .open ? 32 : 16) * rank.strength
                        }
                    } else if threats[target]?.contains(where: {
                        JunqiBattle.resolve($0, against: rank) == .attackerWins
                    }) == true { value -= 45 + 12 * rank.strength }
                }
                if expert && battle != .defenderWins && battle != .bothRemoved {
                    if battle == .flagCaptured { return .move(from: start, to: target) }
                    if intruders.contains(target) { value += 400 }
                    if opponent?.rank == nil, let owner = opponent?.owner {
                        let rear = geometry.home(for: owner).prefix(10).contains(target)
                        value += rank.exchangeEstimate(minePossible: rear)
                    }
                    if variant == .open || variant == .flip {
                        value += followUp(from: start, to: target, rank: rank, seat: seat)
                    } else {
                        var projected = pieces
                        projected[start] = nil
                        projected[target] = pieces[start]
                        let nextMoves = geometry.targets(from: target, for: seat, pieces: projected)
                        let reach = nextMoves.map(distance).min() ?? after
                        value += (after - reach) * 4
                        if rank == .engineer { value += 90 * progress }
                        if opponent == nil {
                            value += partnerMoves.contains(target) ? 25 : 100
                        } else if geometry.home(for: seat).prefix(10).contains(target) {
                            value += 200
                        }
                        if nextMoves.contains(where: goals.contains) { value += 125 }
                        if rank == .engineer && after <= 3 { value += 45 }
                        if after == 1 { value += 75 }
                        if progress > 0 { value += rank.strength * 4 }
                        // A move next to our partner's known flag can guard its approach.
                        if partnerFlags.contains(where: { distanceToFlag in
                            abs(distanceToFlag / geometry.columns - target / geometry.columns)
                                + abs(distanceToFlag % geometry.columns - target % geometry.columns) == 1
                        }) { value += 35 }
                    }
                }
                if exposedFlag {
                    // A move can open a railway to the flag. Check trades and
                    // quiet moves as well as successful captures.
                    if exposesFlag(from: start, to: target, battle: battle, seat: seat) { value -= 2000 }
                    if !intruders.isEmpty { value += 1000 }
                }
                if reversedRecentMove(from: start, to: target) {
                    value -= advanced ? 20 : 10
                }
                // Certain flag captures return above, even when a defense
                // was found first. Positional bonuses cannot outweigh it.
                let defendsFlag = flagThreat.map { threat in
                    target == threat.point && threat.ranks.allSatisfy {
                        JunqiBattle.resolve(rank, against: $0) != .defenderWins
                    }
                } ?? false
                // Keep the ordinary ranking as the tie-breaker, including
                // when every legal move loses. Never prune the last move.
                let preferred = defendsFlag != bestDefendsFlag ? defendsFlag : value > score
                if !preferred && !bestLoses { continue }
                let loses: Bool
                if defendFlipFlag {
                    loses = exposesFlag(from: start, to: target, battle: battle, seat: seat)
                } else if variant == .open && difficulty == .medium {
                    loses = losesInOpen(from: start, to: target, battle: battle, for: seat)
                } else {
                    loses = safety?.losesOnReply(from: start, to: target, rank: rank) ?? false
                }
                if best == nil || (loses != bestLoses ? !loses : preferred) {
                    best = .move(from: start, to: target)
                    bestDefendsFlag = defendsFlag
                    bestLoses = loses
                    score = value
                }
            }
        }
        return best
    }

    private func exposesFlag(from: Int, to: Int, battle: JunqiBattle?, seat: Int) -> Bool {
        var projected = pieces
        projected[from] = nil
        switch battle {
        case .bothRemoved: projected[to] = nil
        case .defenderWins: break
        default: projected[to] = pieces[from]
        }
        let geometry = board
        return geometry.points.contains { source in
            guard projected[source]?.owner == 1 - seat else { return false }
            return geometry.targets(from: source, for: 1 - seat, pieces: projected).contains {
                projected[$0]?.rank == .flag
            }
        }
    }

    /// In Open and Flip a safe landing can threaten another visible piece.
    private func followUp(from: Int, to: Int, rank: JunqiRank, seat: Int) -> Int {
        if canRecapture(from: from, to: to, rank: rank, seat: seat) {
            return -(variant == .flip ? 36 : 24) * max(1, rank.strength)
        }
        let geometry = board
        var next = pieces
        next[from] = nil
        next[to] = pieces[from]
        var gain = 0
        for point in geometry.targets(from: to, for: seat, pieces: next) {
            guard let defender = next[point]?.rank else { continue }
            switch JunqiBattle.resolve(rank, against: defender) {
            case .flagCaptured: gain = 24
            case .attackerWins: gain = max(gain, defender.strength)
            default: break
            }
        }
        guard variant == .flip else { return gain * 6 }
        // Cover more face-down pieces before they are revealed. A piece
        // inside headquarters cannot move again.
        func coveredNeighbors(_ point: Int) -> Int {
            geometry.links.filter {
                ($0.from == point && canFlip($0.to)) || ($0.to == point && canFlip($0.from))
            }.count
        }
        let change = geometry.headquarters.contains(to) ? 0 : coveredNeighbors(to) - coveredNeighbors(from)
        return gain * 18 + change * 15
    }

    /// A flag revealed next to a mobile piece might fall on the very next turn.
    private func revealPoint(for seat: Int, difficulty: BoardDifficulty, distance: (Int) -> Int) -> Int? {
        guard variant == .flip else { return nil }
        let geometry = board
        let options = geometry.points.filter(canFlip)
        guard difficulty != .easy, !options.isEmpty else { return options.first }
        var exposure: [Int: Int] = [:]
        for link in geometry.links {
            for (source, target) in [(link.from, link.to), (link.to, link.from)] {
                guard let piece = pieces[source], let owner = piece.owner,
                      piece.rank?.mobile == true, canFlip(target) else { continue }
                if difficulty == .expert && owner == seat { continue }
                exposure[target, default: 0] += owner == seat ? 1 : 3
            }
        }
        func risk(_ point: Int) -> Int {
            let flagDanger = geometry.links.contains { link in
                guard link.from == point || link.to == point else { return false }
                let neighbor = link.from == point ? link.to : link.from
                return pieces[neighbor]?.rank == .flag && pieces[neighbor]?.owner == seat
            }
            return (flagDanger ? 1000 : 0) + 100 * exposure[point, default: 0] + distance(point)
        }
        return options.min { risk($0) < risk($1) }
    }

    /// Headquarters can hold flags. Send engineers and bombs through the
    /// possible mine rows, especially when fighting on two fronts.
    private func coveredAttack(_ rank: JunqiRank, headquarters: Bool, progress: Int,
                               distance: Int, difficulty: BoardDifficulty) -> Int {
        let hard = difficulty == .hard || difficulty == .expert
        var value = 24 + 4 * rank.strength - distance
        if progress > 0 { value += 2 * rank.strength }
        if hard { value += 2 * progress - distance }
        if headquarters { value += hard ? 290 : 90 }
        if rank == .bomb { value += 20 }
        // Preserve specialists for the mine rows on the four-arm board.
        if hard && seatCount == 4 && distance > 3 && (rank == .engineer || rank == .bomb) {
            value -= 30
        }
        if distance <= 3 {
            if rank == .engineer { value += hard ? 45 : 28 }
            if hard && seatCount == 4 {
                if rank == .engineer { value += 70 }
                else if rank == .bomb { value += 30 }
                else if !headquarters { value -= 25 }
            }
        }
        return value
    }

    /// Recompute attack paths with the origin vacated and the defender removed.
    private func canRecapture(from: Int, to: Int, rank: JunqiRank, seat: Int) -> Bool {
        var after = pieces
        after[from] = nil
        after[to] = pieces[from]
        let geometry = board
        return geometry.points.contains { source in
            guard let piece = after[source], let owner = piece.owner, owner % 2 != seat % 2,
                  let enemy = piece.rank, JunqiBattle.resolve(enemy, against: rank) == .attackerWins else {
                return false
            }
            return geometry.targets(from: source, for: owner, pieces: after).contains(to)
        }
    }
}

private extension JunqiRank {
    /// Use starting rank frequencies and possible mine rows only. Unknown
    /// defenders are never read from the host's private deployment.
    func exchangeEstimate(minePossible: Bool) -> Int {
        var total = 0, count = 0
        for defender in JunqiRank.armySet where defender != .flag && (minePossible || defender != .mine) {
            count += 1
            switch JunqiBattle.resolve(self, against: defender) {
            case .attackerWins: total += defender == .mine ? 8 : defender.strength
            case .bothRemoved: total += defender.strength - strength
            case .defenderWins: total -= strength
            case .flagCaptured: break
            }
        }
        return total * 10 / count
    }
}
