extension Deal {
    // Automatic tribute and return. Two big jokers resist tribute.
    mutating func exchange(_ order: [Int]) {
        guard let first = order.first, let last = order.last else { return }
        let double = table.variant == .guandan && first % 2 == order[1] % 2
        var losers = double ? [last, order[2]] : [last]
        if table.variant == .guandan && losers.flatMap({ hands[$0] }).filter({ $0.rank == 17 }).count == 2 {
            table.turn = first
            return
        }
        func tributeCard(from seat: Int) -> Int {
            let sorted = table.sorted(hands[seat])
            return sorted.last { table.variant != .guandan || !$0.hearts || $0.rank != table.levelRank } ?? sorted.last!
        }
        if double && table.rules == .higherTribute {
            // A tie preserves the usual last-to-first order.
            if table.strength(tributeCard(from: losers[1])) > table.strength(tributeCard(from: last)) {
                losers.reverse()
            }
        }
        for (i, from) in losers.enumerated() {
            let to = order[i]
            let high = tributeCard(from: from)
            let low = table.sorted(hands[to])[0]
            hands[from][hands[from].firstIndex(of: high)!] = low
            hands[to][hands[to].firstIndex(of: low)!] = high
            table.tribute += [Play(seat: from, cards: [high]), Play(seat: to, cards: [low])]
        }
        table.turn = losers[0]
    }

    mutating func climb(_ cards: [Int], by seat: Int, declared: Combination? = nil) {
        if cards.isEmpty {
            table.passed.append(seat)
        } else {
            let play = Play(seat: seat, cards: cards)
            table.leadCombination = declared ?? table.resolve(cards, goingOut: hands[seat].isEmpty)
            if table.variant == .guandan { table.leadLevel = table.level }
            table.lead = play
            table.last = play
            table.passed = []
            if table.variant == .landlord && (table.leadCombination?.tier ?? 0) > 0 {
                table.stake *= 2
            }
            if table.variant == .fiftyK { table.pool += cards.map(\.points).reduce(0, +) }
            if hands[seat].isEmpty {
                table.order.append(seat)
                if roundOver(seat) { return }
            }
        }

        let leader = table.lead!.seat
        let pending = hands.indices.filter { $0 != leader && !hands[$0].isEmpty && !table.passed.contains($0) }
        if pending.isEmpty {
            if table.variant == .fiftyK {
                table.captured[leader % 2] += table.pool
                table.pool = 0
            }
            table.lead = nil
            table.leadCombination = nil
            table.leadLevel = nil
            table.passed = []
            let partner = (leader + 2) % hands.count
            if !hands[leader].isEmpty { table.turn = leader }
            else if [.guandan, .fiftyK].contains(table.variant) && !hands[partner].isEmpty { table.turn = partner }
            else { table.turn = nextPlaying(after: leader) }
        } else {
            table.turn = nextPlaying(after: seat)
        }
    }

    private func nextPlaying(after seat: Int) -> Int {
        for offset in 1...hands.count {
            let next = (seat + offset) % hands.count
            if !hands[next].isEmpty { return next }
        }
        return seat
    }

    private mutating func roundOver(_ winner: Int) -> Bool {
        let n = hands.count
        let first = table.order[0]
        switch table.variant {
        case .landlord:
            let boss = table.landlord!
            let spring = winner == boss ? plays.indices.allSatisfy { $0 == boss || plays[$0] == 0 } : plays[boss] == 1
            if spring { table.stake *= 2 }
            let unit = table.stake * (winner == boss ? 1 : -1)
            finish(hands.indices.map { $0 == boss ? 2 * unit : -unit })
        case .runFast:
            let countLast = table.rules.includes(.countLast)
            var changes = hands.map { $0.count == 1 && !countLast ? 0 : -$0.count * ($0.count == 16 ? 2 : 1) }
            changes[winner] = -changes.reduce(0, +)
            finish(changes)
        case .shangyou:
            guard table.order.count == n - 1 else { return false }
            table.order.append(nextPlaying(after: winner))
            finish(hands.indices.map { n - 1 - 2 * table.order.firstIndex(of: $0)! })
        case .guandan:
            let partner = (first + 2) % 4
            guard table.order.contains(partner) || table.order.count == 3 else { return false }
            table.order += hands.indices.filter { !table.order.contains($0) }
            let steps = 4 - table.order.firstIndex(of: partner)!
            table.dealer = first
            promote(first % 2, by: steps)
            finish(hands.indices.map { $0 % 2 == first % 2 ? steps : -steps })
        case .fiftyK:
            guard table.order.contains((winner + 2) % 4) else { return false }
            table.captured[winner % 2] += table.pool + hands.joined().map(\.points).reduce(0, +)
            table.pool = 0
            finish(hands.indices.map { table.captured[$0 % 2] - 100 })
        case .redTen:
            let side = redTeam.contains(winner)
            guard hands.indices.allSatisfy({ redTeam.contains($0) != side || hands[$0].isEmpty }) else { return false }
            let red = redTeam
            table.revealed = red.map { seat in Play(seat: seat, cards: startRedCards(seat)) }
            finish(hands.indices.map { (red.contains($0) ? n - red.count : -red.count) * (side ? 1 : -1) })
        default: return false
        }
        return true
    }

    mutating func promote(_ team: Int, by steps: Int) {
        let newLevel = table.levels[team] + steps
        if table.levels[team] == 14 && steps > 0 { table.levels = [2, 2] }
        else { table.levels[team] = min(14, newLevel) }
    }
}
