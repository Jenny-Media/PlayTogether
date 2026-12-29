import BoardKit

extension GomokuGame {
    public func usesSearchBudget(at level: BoardDifficulty) -> Bool {
        level == .ultimate || ((level == .hard || level == .expert) && moves.count >= 5)
    }

    /// Develop near the center before searching forcing lines.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> GomokuPoint? {
        let advanced = difficulty == .hard || difficulty == .expert
        guard let stone = turn else { return nil }
        let center = Self.size / 2
        if moves.isEmpty { return GomokuPoint(row: center, column: center) }

        if difficulty == .ultimate {
            var search = GomokuSearch(self)
            return search.choose(for: stone)
        }

        // Once one player has three stones, a four can force the next
        // reply. Give White more work to resolve these defensive lines.
        if usesSearchBudget(at: difficulty) {
            let nodes = difficulty == .hard ? 160 : 1_600
            let limit = PracticeBudget().limit(stone == .white ? 2 * nodes : nodes)
            var search = GomokuSearch(self, nodeLimit: limit)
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
                    // Intersecting open threes are urgent even before a
                    // line reaches four. Medium favors breaking the fork.
                    if !easy { weight += attack.pressure + 2 * defense.pressure }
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
        guard advanced else { return best }
        candidates.sort { $0.rank > $1.rank }
        let expert = difficulty == .expert

        // Compare the strongest answers to the leading opening moves.
        var value = Int.min
        for (point, rank) in candidates.prefix(expert ? 12 : 8) {
            var next = self
            guard next.place(point, by: stone) else { continue }
            let (attack, defense) = threats(at: point, for: stone)
            var continuations = 0
            var risk = 0
            for (reply, _) in candidates where reply != point {
                let (response, followUp) = next.threats(at: reply, for: stone.opponent)
                if followUp.nextWins.count > 1 { continuations += 1 }
                risk = max(risk, response.score + response.pressure + (response.nextWins.count > 1 ? 10_000 : 0))
            }
            // Count ways to create an open four. The opponent can occupy
            // one of these points, so multiple continuations are valuable.
            let initiative = min(continuations, 4) * 80 + attack.pressure * 2 + attack.score
            var net = rank.1 + initiative - risk
            if expert {
                // Favor moves that also break an opposing line.
                net += continuations * 90 + defense.score * 2
            }
            if net > value { value = net; best = point }
        }
        return best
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
