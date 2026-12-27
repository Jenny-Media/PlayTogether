// The comparison tier is nonzero for plays that can cross combination types.
public struct Combination: Hashable, Codable, Sendable {
    public enum Shape: String, Codable, Sendable { case set, straight, pairs, triples, attached, plane, four, bomb }
    public let shape: Shape
    public let power: Int
    public let tier: Int
    init(_ shape: Shape, _ power: Int, _ tier: Int = 0) {
        self.shape = shape
        self.power = power
        self.tier = tier
    }

    func beats(_ other: Self, sameLength: Bool) -> Bool {
        if tier != other.tier { return tier > other.tier }
        return (tier > 0 || (shape == other.shape && sameLength)) && power > other.power
    }
}

extension Table {
    func legalClimb(_ cards: [Int], in hand: [Int]) -> Bool {
        if variant == .runFast {
            if step == 0 && !cards.contains(41) { return false }
            if cards.count == 1 && counts[(turn + 1) % 3] == 1 &&
                hand.contains(where: { $0.rank > cards[0].rank }) {
                // The compulsory ♠3 opening takes priority.
                if step != 0 { return false }
            }
        }
        return resolve(cards, goingOut: cards.count == hand.count) != nil
    }

    private var opening: Combination? {
        guard let lead else { return nil }
        return leadCombination ?? combination(lead.cards, goingOut: true)
    }

    func resolve(_ cards: [Int], goingOut: Bool) -> Combination? {
        guard let lead else { return combination(cards, goingOut: goingOut) }
        guard let previous = opening,
              let play = combination(cards, goingOut: goingOut, answering: previous.shape),
              play.beats(previous, sameLength: lead.cards.count == cards.count) else { return nil }
        return play
    }

    func combination(_ cards: [Int], goingOut: Bool, answering shape: Combination.Shape? = nil) -> Combination? {
        guard !cards.isEmpty else { return nil }
        if variant == .fiftyK && cards.map(\.rank).sorted() == [5, 10, 13] {
            let suits = Set(cards.map(\.suit))
            let power = rules == .equalSuits ? 1 : cards[0].suit + 1
            return Combination(.bomb, suits.count == 1 ? power : 0, 1)
        }
        if cards.allSatisfy({ $0.rank >= 16 }) &&
            ((cards.count == 4 && [.guandan, .fiftyK].contains(variant)) ||
             (cards.count == 2 && [.landlord, .shangyou].contains(variant))) {
            // A ten-card Guan Dan bomb (eight naturals and two wilds) reaches tier 20.
            return Combination(.bomb, 0, 21)
        }
        if variant == .redTen && cards.count == 2 && cards.allSatisfy(\.redTen) {
            return Combination(.bomb, 0, 20)
        }
        if let options = wildcardCombinations(cards, goingOut: goingOut) {
            // Preserve the automatic choice for old replays, hints and computer moves.
            var best: Combination?
            for candidate in options where shape == nil || candidate.shape == shape || candidate.tier > 0 {
                if best == nil || candidate.beats(best!, sameLength: true) { best = candidate }
            }
            return best
        }
        return natural(cards, goingOut: goingOut, answering: shape)
    }

    /// nil means natural cards. Distinct assignments that play identically share one choice.
    func wildcardCombinations(_ cards: [Int], goingOut: Bool) -> [Combination]? {
        guard variant == .guandan, cards.count > 1 else { return nil }
        let fixed = cards.filter { !$0.hearts || $0.rank != levelRank }
        let wilds = cards.count - fixed.count
        guard wilds > 0 else { return nil }
        let suit = min(fixed.first?.suit ?? 2, 3)
        var results = [Combination]()
        // Both heart level cards are wild, but neither can represent a joker.
        for a in 0..<13 {
            for b in (wilds == 2 ? a..<13 : a..<(a + 1)) {
                let choices = [suit * 13 + a, suit * 13 + b]
                guard let candidate = natural(fixed + choices.prefix(wilds), goingOut: goingOut),
                      !results.contains(candidate) else { continue }
                results.append(candidate)
                // A wildcard can also choose a different suit to avoid spending a bomb.
                if candidate.tier == 11 { results.append(Combination(.straight, candidate.power)) }
            }
        }
        return results
    }

    func declarations(_ cards: [Int], goingOut: Bool) -> [Combination] {
        guard let options = wildcardCombinations(cards, goingOut: goingOut) else { return [] }
        guard let lead, let previous = opening else { return options }
        return options.filter { $0.beats(previous, sameLength: lead.cards.count == cards.count) }
    }

    private func natural(_ cards: [Int], goingOut: Bool, answering shape: Combination.Shape? = nil) -> Combination? {
        let n = cards.count
        let groups = Dictionary(grouping: cards, by: \.rank)
        let ranks = groups.keys.sorted()
        let sizes = groups.values.map(\.count).sorted()
        let guan = variant == .guandan
        if ranks.count == 1 {
            // The red pair was handled above. Other multi-card tens have ordinary rank.
            let rank = variant == .redTen && n > 1 ? cards[0].rank : strength(cards[0])
            return n <= 3 ? Combination(.set, rank) : Combination(.bomb, rank, n * 2)
        }
        if n == 5, sizes == [2, 3], let triple = groups.values.first(where: { $0.count == 3 }),
           [.landlord, .runFast, .guandan, .fiftyK, .shangyou].contains(variant) {
            return Combination(.attached, strength(triple[0]))
        }
        if Set(sizes).count == 1, let width = sizes.first {
            let normal = ranks.last! <= 14 && ranks.last! - ranks[0] + 1 == ranks.count
            let low = guan && ranks == Array(3..<(ranks.count + 1)) + [14, 15]
            let high = low ? ranks.count : ranks.last!
            if normal || low {
                switch width {
                case 1 where guan ? n == 5 : n >= 5:
                    if guan && Set(cards.map(\.suit)).count == 1 { return Combination(.bomb, high, 11) }
                    return Combination(.straight, high)
                case 2 where guan ? n == 6 : n >= (variant == .runFast ? 4 : 6):
                    return Combination(.pairs, high)
                case 3 where guan ? n == 6 : n >= 6:
                    // Consecutive triples can also supply the wings of a plane.
                    if shape != .plane { return Combination(.triples, high) }
                default: break
                }
            }
        }
        guard variant == .landlord || variant == .runFast else { return nil }
        if sizes.last == 4, let rank = ranks.first(where: { groups[$0]?.count == 4 }) {
            if variant == .landlord && (n == 6 || sizes == [2, 2, 4]) {
                if n == 6 && rules == .distinctKickers &&
                    (sizes != [1, 1, 4] || (ranks.contains(16) && ranks.contains(17))) { return nil }
                return Combination(.four, rank)
            }
            if variant == .runFast && n == 7 { return Combination(.four, rank) }
        }
        // Choose the actual consecutive triple run, even when a wing is itself a triple.
        let shortFinish = goingOut && !rules.includes(.fullWings)
        for width in 1...max(1, n / 3) where n == width * 5 ||
            (n == width * 4 && (variant == .landlord || shortFinish)) {
            for high in ranks.reversed() where high >= width + 2 && (width == 1 || high < 15) {
                let body = (high - width + 1)...high
                guard body.allSatisfy({ groups[$0]?.count == 3 }) else { continue }
                let wings = groups.filter { !body.contains($0.key) }
                if n == width * 5 && variant == .landlord &&
                    !wings.values.allSatisfy({ $0.count == 2 }) { continue }
                if wings.keys.contains(16) && wings.keys.contains(17) && variant == .landlord { continue }
                return Combination(width == 1 ? .attached : .plane, high)
            }
        }
        return nil
    }

    /// Run Fast makes a reply compulsory. Enumerate each possible body by
    /// rank, independent of the general-purpose hint heuristic.
    func runFastReply(_ hand: [Int]) -> [Int]? {
        guard let lead, let previous = opening else { return nil }
        if legalClimb(hand, in: hand) { return hand }
        let groups = Dictionary(grouping: hand, by: \.rank)
        let ranks = groups.keys.sorted()
        let n = lead.cards.count
        let width: Int
        let length: Int
        switch previous.shape {
        case .set: width = n; length = 1
        case .straight: width = 1; length = n
        case .pairs: width = 2; length = n / 2
        case .triples: width = 3; length = n / 3
        case .attached, .plane:
            // Incomplete wings are legal only when going out, checked above.
            width = 3; length = n / 5
        case .four, .bomb: width = 4; length = 1
        }
        if length > 0, width * length <= n, n <= hand.count {
            for high in ranks where high > previous.power && high >= length + 2 {
                let body = (high - length + 1)...high
                guard body.allSatisfy({ (groups[$0]?.count ?? 0) >= width }) else { continue }
                var cards = body.flatMap { groups[$0]!.prefix(width) }
                // Any remaining ranks can be wings. A consecutive third
                // triple is still usable as wings when answering a plane.
                cards += hand.filter { !body.contains($0.rank) }.prefix(n - cards.count)
                if cards.count == n && legalClimb(cards, in: hand) { return cards }
            }
        }
        for rank in ranks where groups[rank]?.count == 4 {
            let bomb = groups[rank]!
            if legalClimb(bomb, in: hand) { return bomb }
        }
        return nil
    }

    /// Generate representative groups and runs, not the power set of a 27-card hand.
    func suggestion(_ hand: [Int]) -> [Int]? {
        if variant == .runFast && lead != nil { return runFastReply(hand) }
        if legalClimb(hand, in: hand) { return hand }
        let groups = Dictionary(grouping: hand, by: \.rank)
        let keys = groups.keys.sorted { strength(groups[$0]![0]) < strength(groups[$1]![0]) }
        var best: [Int]?
        var priority: (Int, Int, Int)?
        func offer(_ choice: [Int]) {
            guard !choice.isEmpty, legalClimb(choice, in: hand),
                  let shape = resolve(choice, goingOut: choice.count == hand.count) else { return }
            let key = (shape.tier, -choice.count, shape.power)
            if priority == nil || key < priority! { best = choice; priority = key }
        }
        for rank in keys {
            let group = groups[rank]!
            for n in 1...group.count {
                if n < 4, let lead, lead.cards.count != n { continue }
                offer(Array(group.prefix(n)))
            }
            if group.count >= 3 {
                for k in keys where k != rank {
                    offer(Array(group.prefix(3) + groups[k]!.prefix(2)))
                    if variant == .landlord { offer(Array(group.prefix(3) + groups[k]!.prefix(1))) }
                }
                if variant == .runFast {
                    offer(Array(group.prefix(3) + hand.filter { $0.rank != rank }.prefix(2)))
                }
            }
        }
        // Prefer natural replies. Before spending a bomb or passing, try completing
        // a pair or triple with one or both heart level cards.
        if variant == .guandan, let lead, opening?.shape == .set, (2...3).contains(lead.cards.count),
           priority?.0 != 0 {
            let wilds = hand.filter { $0.hearts && $0.rank == levelRank }
            if !wilds.isEmpty {
                for rank in keys where rank < 16 {
                    let naturals = groups[rank]!.filter { !wilds.contains($0) }
                    let needed = lead.cards.count - naturals.count
                    guard !naturals.isEmpty, needed > 0, needed <= wilds.count else { continue }
                    offer(naturals + wilds.prefix(needed))
                }
            }
        }
        offer(hand.filter { $0.rank > 15 })
        if variant == .redTen { offer(hand.filter(\.redTen)) }
        if variant == .fiftyK {
            for suit in -1...3 {
                offer([5, 10, 13].compactMap { rank in groups[rank]?.first { suit == -1 || $0.suit == suit } })
            }
        }
        for width in 1...3 {
            let minRun = width == 1 ? 5 : (width == 2 && variant != .runFast ? 3 : 2)
            for first in 3...14 {
                var run = [Int]()
                for rank in first...14 {
                    guard let group = groups[rank], group.count >= width else { break }
                    run += group.prefix(width)
                    let length = rank - first + 1
                    guard length >= minRun else { continue }
                    if lead == nil || lead?.cards.count == run.count || variant == .guandan { offer(run) }
                    if width == 3 && (variant == .landlord || variant == .runFast) {
                        let other = keys.filter { !(first...rank).contains($0) }
                        let singles = other.flatMap { groups[$0]! }
                        let pairs = other.filter { groups[$0]!.count >= 2 }.flatMap { groups[$0]!.prefix(2) }
                        if variant == .landlord { offer(run + singles.prefix(length)) }
                        offer(run + (variant == .runFast ? singles : pairs).prefix(2 * length))
                    }
                }
            }
        }
        return best
    }
}
