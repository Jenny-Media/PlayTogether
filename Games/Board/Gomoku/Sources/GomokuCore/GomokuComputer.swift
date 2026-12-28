import BoardKit

extension GomokuGame {
    /// Considers every legal point. Equal scores prefer the center, then row-major order.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> GomokuPoint? {
        let advanced = difficulty == .hard || difficulty == .expert
        guard let stone = turn else { return nil }
        let center = Self.size / 2
        if moves.isEmpty { return GomokuPoint(row: center, column: center) }

        if difficulty == .ultimate {
            var search = GomokuSearch(self)
            return search.choose(for: stone)
        }

        var best: GomokuPoint?
        var bestRank = (-1, 0, 0)
        var candidates: [(point: GomokuPoint, rank: (Int, Int, Int))] = []
        for row in 0..<Self.size {
            for column in 0..<Self.size {
                let point = GomokuPoint(row: row, column: column)
                guard canPlace(at: point) else { continue }
                let (attack, defense) = threats(at: point, for: stone)
                let priority: Int
                if attack.wins {
                    priority = 4
                } else if difficulty == .easy {
                    // Notice an uninterrupted four. Broken threats need a closer look.
                    priority = defense.straightFour ? 3 : 0
                } else if defense.wins {
                    priority = 3
                } else if attack.nextWins.count > 1 {
                    priority = 2
                } else if defense.nextWins.count > 1 {
                    priority = 1
                } else {
                    priority = 0
                }
                let dx = column - center
                let dy = row - center
                var weight: Int
                if advanced {
                    weight = attack.score + defense.score + attack.pressure + defense.pressure
                } else {
                    let easy = difficulty == .easy
                    let block = stone == .black ? defense.score * 3 / 2 : defense.score * 13 / 10
                    weight = attack.score + (easy ? defense.score / 2 : block)
                    // Let White develop. Reward a wider front only where
                    // there's already a line to extend or defend.
                    if stone == .black, attack.score + defense.score > 0 {
                        weight += min(abs(dx) + abs(dy), 6) * (easy ? 9 : 5)
                    }
                }
                let rank = (priority, attack.wins ? 0 : weight, -(dx * dx + dy * dy))
                if advanced { candidates.append((point, rank)) }
                if rank > bestRank {
                    best = point
                    bestRank = rank
                }
            }
        }
        guard advanced, bestRank.0 < 2 else { return best }
        candidates.sort { $0.rank > $1.rank }
        let expert = difficulty == .expert
        var budget = expert ? 48 : 14
        let points = candidates.map(\.point)
        if let win = forcingWin(points: points, forcedBlock: nil, depth: expert ? 7 : 4, budget: &budget) {
            return win
        }
        if bestRank.0 == 1 { return best }

        // Compare the strongest answers to the leading moves. A forced block
        // gives us the initiative, even when the first move scores less.
        var value = Int.min
        for (point, rank) in candidates.prefix(expert ? 12 : 8) {
            var next = self
            guard next.place(point, by: stone) else { continue }
            let (attack, defense) = threats(at: point, for: stone)
            let forced = attack.nextWins.first
            var continuations = 0
            var risk = 0
            for (reply, _) in candidates where reply != point && (forced == nil || forced == reply) {
                let (response, followUp) = next.threats(at: reply, for: stone.opponent)
                if followUp.nextWins.count > 1 { continuations += 1 }
                risk = max(risk, response.score + response.pressure + (response.nextWins.count > 1 ? 10_000 : 0))
            }
            // Count ways to create an open four. The opponent can occupy
            // one of these points, so multiple continuations are valuable.
            let initiative = min(continuations, 4) * 80 + attack.pressure * 2 + attack.score
            var net = rank.1 + initiative - risk + (forced == nil ? 0 : 60)
            if expert {
                // A plausible attack can still let the opponent force a win
                // along a different line. Check replies constrained by our four.
                var replyBudget = 24
                if next.forcingWin(points: points, forcedBlock: forced, depth: 4, budget: &replyBudget) != nil {
                    net -= 50_000
                }
                // Favor moves that also break an opposing line. Preserve a
                // developing threat over spending a four for a single reply.
                net += continuations * 90 + defense.score * 2
                if forced == nil { net += 250 }
            }
            if net > value { value = net; best = point }
        }
        return best
    }

    /// Search continuous fours. Each defender reply must fill the attacker's
    /// only winning point. A counter-threat also constrains our next move.
    private func forcingWin(points: [GomokuPoint], forcedBlock: GomokuPoint?,
                            depth: Int, budget: inout Int) -> GomokuPoint? {
        guard let stone = turn, depth > 0, budget > 0 else { return nil }
        budget -= 1
        for point in points where (forcedBlock == nil || forcedBlock == point) && canPlace(at: point) {
            let attack = threats(at: point, for: stone).0
            if attack.wins || attack.nextWins.count > 1 { return point }
            guard depth > 1, budget > 0, let block = attack.nextWins.first else { continue }
            var next = self
            guard next.place(point, by: stone) else { continue }
            let answer = next.threats(at: block, for: stone.opponent).0
            guard !answer.wins, answer.nextWins.count < 2, next.place(block, by: stone.opponent) else { continue }
            if next.forcingWin(points: points, forcedBlock: answer.nextWins.first,
                               depth: depth - 1, budget: &budget) != nil { return point }
        }
        return nil
    }

    private struct Threats {
        var wins = false
        var straightFour = false
        // Two different winning replies cannot both be blocked in one turn.
        var nextWins: Set<GomokuPoint> = []
        var score = 0
        var openThrees = 0
        var pressure: Int {
            // Two intersecting open threes can force a fork on the next move.
            openThrees * 65 + (openThrees >= 2 ? 1500 : 0)
        }

        mutating func record(stones: Int, gap: GomokuPoint?) {
            switch stones {
            case 4: wins = true
            case 3:
                if let gap { nextWins.insert(gap) }
                score += 100
            case 2: score += 10
            case 1: score += 1
            default: break
            }
        }
    }

    /// Each five-point window containing the candidate can help at most one color.
    /// Looking at complete windows also catches broken lines and edge threats.
    private func threats(at point: GomokuPoint, for color: GomokuStone) -> (Threats, Threats) {
        var attack = Threats()
        var defense = Threats()
        for axis in Self.axes {
            var priorAttack = false, priorDefense = false
            var openAttack = false, openDefense = false
            for start in -4...0 {
                guard point.offset(axis, by: start).index != nil,
                      point.offset(axis, by: start + 4).index != nil else { continue }
                var friendly = 0
                var enemy = 0
                var gap: GomokuPoint?
                for step in start...(start + 4) where step != 0 {
                    let neighbor = point.offset(axis, by: step)
                    if let occupant = stone(at: neighbor) {
                        if occupant == color { friendly += 1 } else { enemy += 1 }
                    } else {
                        gap = neighbor
                    }
                }
                // Adjacent five-cell windows with the same three stones
                // give an open four after filling the gap between their ends.
                let emptyStart = start != 0 && stone(at: point.offset(axis, by: start)) == nil
                let emptyEnd = start != -4 && stone(at: point.offset(axis, by: start + 4)) == nil
                if priorAttack && emptyEnd && friendly == 2 && enemy == 0 { openAttack = true }
                if priorDefense && emptyEnd && enemy == 2 && friendly == 0 { openDefense = true }
                priorAttack = friendly == 2 && enemy == 0 && emptyStart
                priorDefense = enemy == 2 && friendly == 0 && emptyStart
                if enemy == 0 { attack.record(stones: friendly, gap: gap) }
                if enemy == 4 && (start == -4 || start == 0) { defense.straightFour = true }
                if friendly == 0 { defense.record(stones: enemy, gap: gap) }
            }
            if openAttack { attack.openThrees += 1 }
            if openDefense { defense.openThrees += 1 }
        }
        return (attack, defense)
    }
}
