extension Table {
    // Trump is a fifth suit, including level cards and jokers.
    func family(_ id: Int) -> Int { id.rank == levelRank || id.rank >= 16 || id.suit == trump ? 4 : id.suit }

    /// Level cards and jokers follow trump even when the printed suit differs.
    public var trickLeadIsTrump: Bool {
        guard let card = trick.first?.cards.first else { return false }
        return family(card) == 4
    }

    func weight(_ id: Int) -> Int {
        // The twelve ordinary ranks occupy 2...13, immediately below side levels.
        if id.rank >= 16 { return id.rank }
        if id.rank == levelRank { return id.suit == trump ? 15 : 14 }
        let natural = id.rank == 15 ? 2 : id.rank
        return natural > level ? natural - 1 : natural
    }

    private func pairs(_ cards: [Int]) -> [Int] {
        let groups = Dictionary(grouping: cards, by: \.face)
        return sorted(groups.values.filter { $0.count == 2 }.map { $0[0] })
    }

    private func train(_ cards: [Int], length: Int) -> [Int]? {
        let paired = pairs(cards)
        for card in paired {
            var result = [Int]()
            for offset in 0..<length {
                guard let found = paired.first(where: { weight($0) == weight(card) + offset }) else { break }
                result += [found.face, found.face + 54]
            }
            if result.count == length * 2 { return result }
        }
        return nil
    }

    func trickShape(_ cards: [Int]) -> Bool {
        guard let first = cards.first, cards.allSatisfy({ family($0) == family(first) }) else { return false }
        return cards.count == 1 || (cards.count.isMultiple(of: 2) && train(cards, length: cards.count / 2) != nil)
    }

    func legalTrick(_ cards: [Int], in hand: [Int]) -> Bool {
        trickRejection(cards, in: hand) == nil
    }

    func trickRejection(_ cards: [Int], in hand: [Int]) -> PlayRejection? {
        guard let opening = trick.first?.cards else { return trickShape(cards) ? nil : .trickLead }
        guard cards.count == opening.count else { return .matchCount }
        let suit = family(opening[0])
        let suited = hand.filter { family($0) == suit }
        let played = cards.filter { family($0) == suit }
        guard played.count == min(suited.count, cards.count) else { return .followSuit }
        if cards.count == 1 || suited.count < cards.count { return nil }
        if train(suited, length: cards.count / 2) != nil {
            if trickShape(cards) { return nil }
            return cards.count == 2 ? .followPair : .followTrain
        }
        return pairs(cards).count == min(pairs(suited).count, cards.count / 2) ? nil : .usePairs
    }

    func trickSuggestion(_ hand: [Int]) -> [Int] {
        guard let opener = trick.first?.cards else {
            for suit in 0...4 {
                let group = hand.filter { family($0) == suit }
                if let sequence = train(group, length: 2) { return sequence }
                if let pair = train(group, length: 1) { return pair }
            }
            return [hand[0]]
        }
        let suit = family(opener[0]), count = opener.count
        let suited = hand.filter { family($0) == suit }
        if count == 1 { return [suited.first ?? hand[0]] }
        if let run = train(suited, length: count / 2) { return run }
        let paired = pairs(suited).flatMap { [$0.face, $0.face + 54] }
        let rest = suited.filter { !paired.contains($0) } + hand.filter { family($0) != suit }
        return Array((paired + rest).prefix(count))
    }

    func trickStrength(_ cards: [Int]) -> Int {
        let suit = family(cards[0])
        guard trickShape(cards), suit == 4 || suit == family(trick[0].cards[0]) else { return -1 }
        return (suit == 4 ? 100 : 0) + cards.map(weight).max()!
    }
}

extension Deal {
    mutating func playTrick(_ cards: [Int], by seat: Int) {
        table.trick.append(Play(seat: seat, cards: cards))
        table.turn = (seat + 1) % 4
        guard table.trick.count == 4 else { return }
        let winner = table.trick.max { table.trickStrength($0.cards) < table.trickStrength($1.cards) }!.seat
        table.captured[winner % 2] += table.trick.flatMap(\.cards).map(\.points).reduce(0, +)
        table.turn = winner
        table.previousTrick = table.trick
        table.trick = []
        guard hands[winner].isEmpty else { return }
        let defenders = table.dealer % 2
        table.bottom = kitty
        if winner % 2 != defenders {
            let multiplier = table.rules == .flatBottom ? 2 : cards.count * 2
            table.captured[winner % 2] += kitty.map(\.points).reduce(0, +) * multiplier
        }
        let attack = table.captured[1 - defenders]
        let team = attack >= 80 ? 1 - defenders : defenders
        let delta = attack == 0 ? 3 : (attack < 40 ? 2 : (attack < 80 ? 1 : (attack - 80) / 40))
        promote(team, by: delta)
        table.dealer = (table.dealer + (attack >= 80 ? 1 : 2)) % 4
        finish(hands.indices.map { $0 % 2 == team ? max(1, delta) : -max(1, delta) })
    }
}
