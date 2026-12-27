/// Lexicographic rank vectors, without suit tie breakers. Front hands allow
/// only high card, pair and three of a kind. Golden Flower has its own order.
enum Poker {
    static func rank(_ cards: [Int], flower: Bool = false) -> [Int] {
        let ranks = cards.map { $0.rank == 15 ? 2 : $0.rank }.sorted(by: >)
        let buckets = Dictionary(grouping: ranks, by: { $0 })
        let keys = buckets.keys.sorted { (buckets[$0]!.count, $0) > (buckets[$1]!.count, $1) }
        let counts = keys.map { buckets[$0]!.count }
        if flower && counts == [3] { return [5] + keys }
        if cards.count == 5 || flower {
            let flush = Set(cards.map(\.suit)).count == 1
            let wheel = ranks == (flower ? [14, 3, 2] : [14, 5, 4, 3, 2])
            let straight = wheel || (keys.count == cards.count && ranks[0] - ranks.last! == cards.count - 1)
            let high = wheel ? cards.count : ranks[0]
            if flush && straight { return [flower ? 4 : 8, high] }
            if counts == [4, 1] { return [7] + keys }
            if counts == [3, 2] { return [6] + keys }
            if flush { return [flower ? 3 : 5] + ranks }
            if straight { return [flower ? 2 : 4, high] }
        }
        if counts.first == 3 { return [3] + keys }
        if counts.prefix(2) == [2, 2] { return [2] + keys }
        if counts.first == 2 { return [1] + keys }
        return [0] + keys
    }

    static func rows(_ cards: [Int]) -> [[Int]] {
        [Array(cards.prefix(3)), Array(cards[3..<8]), Array(cards.suffix(5))]
    }

    static func valid(_ cards: [Int]) -> Bool {
        guard cards.count == 13 else { return false }
        let values = rows(cards).map { rank($0) }
        return !values[1].lexicographicallyPrecedes(values[0]) && !values[2].lexicographicallyPrecedes(values[1])
    }

    static func arrange(_ cards: [Int]) -> [Int] {
        // Keep the strongest five, then the strongest five from the remaining eight.
        func strongest(_ hand: [Int]) -> [Int] {
            var best = [Int](), value = [Int]()
            for a in 0..<(hand.count - 4) {
                for b in (a + 1)..<(hand.count - 3) {
                    for c in (b + 1)..<(hand.count - 2) {
                        for d in (c + 1)..<(hand.count - 1) {
                            for e in (d + 1)..<hand.count {
                                let choice = [hand[a], hand[b], hand[c], hand[d], hand[e]]
                                let strength = rank(choice)
                                if value.lexicographicallyPrecedes(strength) { value = strength; best = choice }
                            }
                        }
                    }
                }
            }
            return best
        }
        let back = strongest(cards)
        let rest = cards.filter { !back.contains($0) }
        let middle = strongest(rest)
        return rest.filter { !middle.contains($0) } + middle + back
    }
}

extension Table {
    func nextLive(after seat: Int) -> Int? {
        (1..<counts.count).map { (seat + $0) % counts.count }.first { !folded.contains($0) }
    }
}

extension Deal {
    mutating func scoreLayouts() {
        table.revealed = layouts
        var points = Array(repeating: 0, count: hands.count)
        for (i, a) in layouts.enumerated() {
            for b in layouts.dropFirst(i + 1) {
                var total = 0
                for (x, y) in zip(Poker.rows(a.cards), Poker.rows(b.cards)) {
                    let left = Poker.rank(x), right = Poker.rank(y)
                    if left != right { total += left.lexicographicallyPrecedes(right) ? -1 : 1 }
                }
                if abs(total) == 3 && table.rules != .noSweepBonus { total *= 2 }
                points[a.seat] += total
                points[b.seat] -= total
            }
        }
        finish(points)
    }

    mutating func flower(_ action: CardAction, by seat: Int) {
        if action == .peek { table.seen.append(seat); return }
        if action == .fold {
            table.folded.append(seat)
        } else {
            if action == .raise { table.stake += 1 }
            var cost = table.stake * (table.seen.contains(seat) ? 2 : 1)
            if case .compare(let opponent) = action {
                cost *= 2
                // On an exact tie the challenger loses. Only publish who dropped out.
                let won = Poker.rank(hands[opponent], flower: true).lexicographicallyPrecedes(
                    Poker.rank(hands[seat], flower: true))
                table.folded.append(won ? opponent : seat)
            }
            table.pool += cost
            table.contributions[seat] += cost
        }
        let active = hands.indices.filter { !table.folded.contains($0) }
        let turnsPerSeat = table.rules == .shortGame ? 3 : 6
        if active.count == 1 || table.step - table.seen.count >= hands.count * turnsPerSeat {
            let winner = active.max { Poker.rank(hands[$0], flower: true).lexicographicallyPrecedes(
                Poker.rank(hands[$1], flower: true)) }!
            table.order = [winner]
            if active.count > 1 { table.revealed = active.map { Play(seat: $0, cards: hands[$0]) } }
            finish(hands.indices.map { ($0 == winner ? table.pool : 0) - table.contributions[$0] })
        } else {
            table.turn = table.nextLive(after: seat)!
        }
    }
}
