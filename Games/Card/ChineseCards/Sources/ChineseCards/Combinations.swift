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
        climbRejection(cards, in: hand) == nil
    }

    func climbRejection(_ cards: [Int], in hand: [Int]) -> PlayRejection? {
        if variant == .runFast && step == 0 && !cards.contains(41) { return .openingSpadeThree }
        // Only recommend a higher single if a single can answer the lead.
        if let reason = climbResult(cards, goingOut: cards.count == hand.count).rejection {
            return reason
        }
        if variant == .runFast && step != 0 && cards.count == 1 && counts[(turn + 1) % 3] == 1 &&
            hand.contains(where: { $0.rank > cards[0].rank }) {
            return .highestSingle
        }
        return nil
    }

    private var opening: Combination? {
        guard let lead else { return nil }
        return leadCombination ?? combination(lead.cards, goingOut: true)
    }

    func resolve(_ cards: [Int], goingOut: Bool) -> Combination? {
        climbResult(cards, goingOut: goingOut).play
    }

    private func climbResult(_ cards: [Int], goingOut: Bool) -> (play: Combination?, rejection: PlayRejection?) {
        let previous = opening
        let play = combination(cards, goingOut: goingOut, answering: previous?.shape)
        guard let lead else { return (play, play == nil ? .invalid : nil) }
        guard let previous else { return (nil, .invalid) }
        let sameLength = lead.cards.count == cards.count
        if let play, play.beats(previous, sameLength: sameLength) { return (play, nil) }
        // Joker rockets and the two red tens are absolute winners in their own games.
        if previous.tier == 21 || (variant == .redTen && previous.tier == 20) {
            return (nil, .unbeatable)
        }
        if let play, previous.tier > 0 || play.shape == previous.shape && sameLength {
            return (nil, .tooLow)
        }
        let pair = previous.shape == .set && lead.cards.count == 2
        return (nil, pair ? .beatPair : .wrongShape)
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

    /// Fill the missing ranks of the lead shape and of bombs. Keep the actual
    /// card IDs so the same resolver used for manual play decides what beats the lead.
    private func guanDanReplies(_ hand: [Int], to lead: Combination, count: Int, offer: ([Int]) -> Void) {
        let wilds = hand.filter { $0.hearts && $0.rank == levelRank }
        let groups = Dictionary(grouping: hand.filter { !wilds.contains($0) }, by: \.rank)
        let ranks = groups.keys.sorted()

        func complete(_ cards: [Int], size: Int) {
            let missing = size - cards.count
            guard missing <= wilds.count else { return }
            offer(cards + wilds.prefix(missing))
        }

        if !wilds.isEmpty {
            switch lead.shape {
            case .set where count == 2 || count == 3:
                for rank in ranks where rank < 16 && groups[rank]!.count < count {
                    complete(groups[rank]!, size: count)
                }
            case .attached:
                for rank in ranks where rank < 16 {
                    let triple = groups[rank]!.prefix(3)
                    guard triple.count + wilds.count >= 3 else { continue }
                    for other in ranks where other != rank {
                        let pair = groups[other]!.prefix(2)
                        // A pair of real jokers is allowed, but wilds cannot stand in for one.
                        guard other < 16 || pair.count == 2 else { continue }
                        complete(Array(triple + pair), size: 5)
                    }
                }
            default: break
            }
            // A bomb can answer any shape, including a single. Larger bombs
            // can also be needed to beat an existing bomb of the same rank.
            for rank in ranks where rank < 16 {
                let cards = groups[rank]!
                for extra in 1...wilds.count where cards.count + extra >= 4 {
                    offer(cards + wilds.prefix(extra))
                }
            }
        }

        func runs(width: Int, length: Int, suited: Bool = false) {
            // The only low runs are A2345, AA2233 and AAA222.
            let low = [14, 15] + Array(3..<(length + 1))
            let sequences = [low] + (3...(15 - length)).map { Array($0..<($0 + length)) }
            for sequence in sequences {
                if suited {
                    for suit in 0..<4 {
                        let cards = sequence.compactMap { rank in groups[rank]?.first { $0.suit == suit } }
                        complete(cards, size: length)
                    }
                } else {
                    let cards = sequence.flatMap { (groups[$0] ?? []).prefix(width) }
                    complete(cards, size: width * length)
                }
            }
        }
        switch lead.shape {
        case .straight: runs(width: 1, length: 5)
        case .pairs: runs(width: 2, length: 3)
        case .triples: runs(width: 3, length: 2)
        default: break
        }
        if lead.tier <= 11 { runs(width: 1, length: 5, suited: true) }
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
            guard !choice.isEmpty, variant != .runFast || legalClimb(choice, in: hand),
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
        // Prefer an ordinary natural reply before using wilds or spending a bomb.
        if variant == .guandan, let lead, let opening, priority?.0 != 0 {
            guanDanReplies(hand, to: opening, count: lead.cards.count, offer: offer)
        }
        return best
    }
}
