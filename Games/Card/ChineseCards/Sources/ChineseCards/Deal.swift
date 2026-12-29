import CardKit
import Foundation

public enum Variant: String, CaseIterable, Codable, Sendable {
    case landlord, runFast, guandan, thirteen, tractor, shangyou, fiftyK, redTen, goldenFlower

    public var rulesets: [CardRuleset] {
        switch self {
        case .landlord: [.standard, .distinctKickers]
        case .runFast: [.standard, .fullWings, .countLast, .fullWingsCountLast]
        case .guandan: [.standard, .higherTribute]
        case .thirteen: [.standard, .noSweepBonus]
        case .tractor: [.standard, .flatBottom]
        case .shangyou: [.standard, .noTribute]
        case .fiftyK: [.standard, .equalSuits]
        case .redTen: [.standard, .openTeams]
        case .goldenFlower: [.standard, .shortGame]
        }
    }

    public var seats: ClosedRange<Int> {
        switch self {
        case .landlord, .runFast: 3...3
        case .thirteen: 2...4
        case .shangyou: 3...6
        case .redTen: 4...5
        case .goldenFlower: 2...6
        default: 4...4
        }
    }

    func deck(_ count: Int) -> [Int] {
        switch self {
        case .runFast: (0..<52).filter { ($0.rank != 15 || $0.suit == 3) && $0 != 39 }
        case .guandan, .tractor, .fiftyK: Array(0..<108)
        case .landlord, .shangyou: Array(0..<54)
        case .redTen: (0..<52).filter { count == 4 || ![1, 14].contains($0) }
        case .thirteen, .goldenFlower: Array(0..<52)
        }
    }

    func handSize(_ count: Int) -> Int {
        switch self {
        case .landlord: 17
        case .tractor: 25
        case .goldenFlower: 3
        case .thirteen: 13
        default: deck(count).count / count
        }
    }
}

// CardKit's stable face ID, followed by the small and big jokers. Copy two starts at 54.
extension Int {
    var face: Int { self % 54 }
    var suit: Int { face / 13 }
    var rank: Int { face >= 52 ? face - 36 : (face % 13 + 11) % 13 + 3 }
    var hearts: Bool { suit == 2 }
    var redTen: Bool { rank == 10 && (suit == 0 || hearts) }
    var points: Int { rank == 5 ? 5 : (rank == 10 || rank == 13 ? 10 : 0) }
}

public enum CardAction: Equatable, Codable, Sendable {
    case bid(Int), play([Int]), pass, chooseTrump(Int), bury([Int]), arrange([Int])
    case declare([Int], Combination)
    case peek, follow, raise, compare(Int), fold
}

public enum Stage: String, Codable, Sendable {
    case bid, climb, trump, bury, trick, arrange, compare, finished
}

public struct Play: Codable, Equatable, Sendable {
    public let seat: Int
    public let cards: [Int]
}

public struct Table: Equatable, Codable, Sendable {
    public let variant: Variant
    var customRules: CardRuleset?
    public var rules: CardRuleset { customRules ?? .standard }
    public internal(set) var redHolders: [Int]?
    public var counts: [Int]
    public var scores: [Int]
    public internal(set) var number: Int
    public var turn: Int
    public var stage: Stage
    public var step = 0
    public var changes: [Int] = []
    public var order: [Int] = []
    public var lead: Play?
    // An ambiguous reply must keep the shape it used to beat the last play.
    public internal(set) var leadCombination: Combination?
    // Guan Dan promotes the winners before the final play is displayed.
    public internal(set) var leadLevel: Int?
    public var last: Play?
    public var passed = [Int]()
    public var bottom = [Int]()
    public var bids = [Int]()
    public var landlord: Int?
    public var stake = 1
    public var levels = [2, 2]
    public var dealer = 0
    public var tribute = [Play]()
    public var trump = 0
    public var trick = [Play]()
    public var previousTrick = [Play]()
    public var captured = [0, 0]
    public var pool = 0
    public var seen = [Int]()
    public var folded = [Int]()
    public var contributions = [Int]()
    public var revealed = [Play]()
    public var finished: Bool { stage == .finished }
    public var level: Int { levels[dealer % 2] }
    var levelRank: Int { level == 2 ? 15 : level }

    func strength(_ id: Int) -> Int {
        if variant == .redTen && id.redTen { return 18 }
        if variant == .guandan && id.rank == levelRank { return 16 }
        if id.rank >= 16 { return id.rank + 1 }
        return id.rank
    }

    func sorted(_ hand: [Int]) -> [Int] {
        hand.sorted { a, b in
            if variant == .tractor {
                return (family(a), weight(a), a) < (family(b), weight(b), b)
            }
            return (strength(a), a.face, a) < (strength(b), b.face, b)
        }
    }
}

/// Explanations use only the public table and the acting player's own hand.
public enum PlayRejection: Equatable, Sendable {
    case invalid, openingSpadeThree, highestSingle, tooLow, unbeatable, wrongShape, beatPair
    case trickLead, matchCount, followSuit, followPair, followTrain, usePairs
}

/// The only round data sent to guests or used to choose a computer's moves.
public struct PlayerView: Codable, Equatable, Sendable {
    public let table: Table
    public let seat: Int
    public let hand: [Int]
    public var canAct: Bool { table.turn == seat && !table.finished && table.counts.indices.contains(seat) }

    public func playRejection(for cards: [Int]) -> PlayRejection? {
        guard canAct, owns(cards) else { return .invalid }
        switch table.stage {
        case .climb: return table.climbRejection(cards, in: hand)
        case .trick: return table.trickRejection(cards, in: hand)
        default: return .invalid
        }
    }

    /// Use the same interpretation as an ordinary play, including the shape being answered.
    public func playableCombination(for cards: [Int]) -> Combination? {
        guard table.stage == .climb, accepts(.play(cards)) else { return nil }
        return table.resolve(cards, goingOut: cards.count == hand.count)
    }

    /// The host recomputes this list before accepting any declared wildcard play.
    public func declarations(for cards: [Int]) -> [Combination] {
        guard canAct, table.stage == .climb, table.variant == .guandan, owns(cards) else { return [] }
        return table.declarations(cards, goingOut: cards.count == hand.count)
    }

    public func accepts(_ move: CardAction) -> Bool {
        guard canAct else { return false }
        let t = table
        switch (t.stage, move) {
        case (.bid, .bid(let value)):
            return value == 0 || ((1...3).contains(value) && value > (t.bids.max() ?? 0))
        case (.trump, .chooseTrump(let suit)): return (0..<4).contains(suit)
        case (.bury, .bury(let cards)): return cards.count == 8 && owns(cards)
        case (.arrange, .arrange(let cards)): return cards.count == 13 && owns(cards) && Poker.valid(cards)
        case (.climb, .play(let cards)), (.trick, .play(let cards)): return playRejection(for: cards) == nil
        case (.climb, .declare(let cards, let play)): return declarations(for: cards).contains(play)
        case (.climb, .pass):
            return t.lead != nil && (t.variant != .runFast || t.runFastReply(hand) == nil)
        case (.compare, .peek): return !t.seen.contains(seat)
        case (.compare, .raise): return t.stake < 5
        case (.compare, .fold), (.compare, .follow): return true
        case (.compare, .compare(let other)):
            return t.counts.indices.contains(other) && other != seat && !t.folded.contains(other)
        default: return false
        }
    }

    private func owns(_ cards: [Int]) -> Bool {
        !cards.isEmpty && cards.count <= hand.count && Set(cards).count == cards.count && Set(cards).isSubset(of: hand)
    }

    public func suggestion() -> CardAction? {
        guard canAct else { return nil }
        let t = table
        switch t.stage {
        case .bid:
            let high = hand.filter { $0.rank >= 15 }.count
            let target = min(3, high / 2 + (hand.contains(53) ? 1 : 0))
            return .bid(target > (t.bids.max() ?? 0) ? target : 0)
        case .climb:
            if let leader = t.lead?.seat, t.variant == .landlord, t.landlord != seat, t.landlord != leader,
               t.counts[leader] <= 2 {
                // Yield to a teammate only if we cannot finish the hand ourselves.
                return t.legalClimb(hand, in: hand) ? .play(hand) : .pass
            }
            return t.suggestion(hand).map(CardAction.play) ?? .pass
        case .trump:
            let counts = (0..<4).map { suit in hand.filter { $0.suit == suit }.count }
            return .chooseTrump(counts.firstIndex(of: counts.max()!)!)
        case .bury:
            let choices = hand.sorted { (t.family($0) == 4 ? 1 : 0, $0.points, t.weight($0), $0) <
                (t.family($1) == 4 ? 1 : 0, $1.points, t.weight($1), $1) }
            return .bury(Array(choices.prefix(8)))
        case .trick: return .play(t.trickSuggestion(hand))
        case .arrange: return .arrange(Poker.arrange(hand))
        case .compare:
            if !t.seen.contains(seat) { return .peek }
            let rank = Poker.rank(hand, flower: true)
            if t.stake > 2 && rank[0] == 0 && rank[1] < 13 { return .fold }
            if rank[0] >= 1 && t.stake < 3 { return .raise }
            if t.step >= 2 * t.counts.count, let target = t.nextLive(after: seat) { return .compare(target) }
            return .follow
        case .finished: return nil
        }
    }
}

/// Only host saves contain the deal. Rebuild derived state by replaying legal actions.
public struct Deal: Equatable, Codable, Sendable {
    struct Start: Equatable, Codable, Sendable {
        let variant: Variant
        let deck: [Int]
        var scores: [Int]
        var number: Int
        var levels: [Int]
        let dealer: Int
        let previous: [Int]
        var customRules: CardRuleset? = nil
    }

    private var start: Start
    private var actions: [CardAction] = []
    public internal(set) var table: Table
    var hands: [[Int]]
    var kitty: [Int]
    var redTeam: [Int]
    var plays: [Int]
    var layouts: [Play] = []
    private var resetSeries = false

    public init(_ variant: Variant, seats: Int, seed: UInt64? = nil, rules: CardRuleset = .standard) throws {
        guard variant.seats.contains(seats) else { throw CardError.invalidDeal }
        let deck = CardDeck(variant.deck(seats))
        try self.init(start: Start(variant: variant, deck: (seed.map(deck.shuffled(seed:)) ?? deck.shuffled()).cards,
                                   scores: Array(repeating: 0, count: seats), number: 1, levels: [2, 2],
                                   dealer: 0, previous: [], customRules: rules == .standard ? nil : rules))
    }

    init(start: Start) throws {
        let kind = start.variant, n = start.scores.count
        guard kind.seats.contains(n), kind.rulesets.contains(start.customRules ?? .standard),
              start.scores.indices.contains(start.dealer),
              (1...1_000_000).contains(start.number), start.scores.allSatisfy({ (-1_000_000_000...1_000_000_000).contains($0) }),
              start.levels.count == 2, start.levels.allSatisfy({ (2...14).contains($0) }),
              start.previous.isEmpty || start.previous.sorted() == Array(0..<n),
              start.deck.sorted() == kind.deck(n) else { throw CardError.invalidDeal }
        self.start = start
        let deal = try CardDeck(start.deck).deal(players: n, cardsEach: kind.handSize(n))
        hands = deal.hands
        kitty = deal.stock
        redTeam = hands.indices.filter { deal.hands[$0].contains(where: \.redTen) }
        plays = Array(repeating: 0, count: n)
        table = Table(variant: kind, customRules: start.customRules, counts: hands.map(\.count), scores: start.scores,
                      number: start.number, turn: start.dealer, stage: .climb,
                      levels: start.levels, dealer: start.dealer)
        switch kind {
        case .landlord: table.stage = .bid
        case .runFast: table.turn = hands.firstIndex { $0.contains(41) }!
        case .guandan: exchange(start.previous)
        case .shangyou:
            for (index, card) in kitty.enumerated() { hands[index].append(card) }
            kitty.removeAll()
            if table.rules != .noTribute { exchange(start.previous) }
        case .redTen:
            if table.rules == .openTeams { table.redHolders = redTeam }
        case .tractor:
            table.stage = .trump
            hands[start.dealer] += kitty
            kitty.removeAll()
        case .thirteen: table.stage = .arrange
        case .goldenFlower:
            table.stage = .compare
            table.contributions = Array(repeating: 1, count: n)
            table.pool = n
        default: break
        }
        table.counts = hands.map(\.count)
    }

    func startRedCards(_ seat: Int) -> [Int] {
        start.deck.enumerated().compactMap { index, id in index % hands.count == seat && id.redTen ? id : nil }
    }

    public func view(for seat: Int) -> PlayerView {
        let visible = hands.indices.contains(seat) && (table.variant != .goldenFlower || table.seen.contains(seat) || table.finished)
        var shown = table
        if table.variant == .tractor && table.finished {
            // Settlement has already advanced the series. Show the defenders and
            // levels that went with this hand's trump, kitty and trick points.
            shown.dealer = start.dealer
            shown.levels = start.levels
        }
        return PlayerView(table: shown, seat: seat, hand: visible ? shown.sorted(hands[seat]) : [])
    }

    public mutating func apply(_ move: CardAction, by seat: Int) throws {
        guard view(for: seat).accepts(move) else { throw CardError.invalidPlay }
        actions.append(move)
        table.step += 1
        switch move {
        case .bid(let value):
            table.bids.append(value)
            let high = table.bids.max()!
            if high == 3 || table.bids.count == 3 {
                if high == 0 {
                    let next = Start(variant: .landlord, deck: start.deck.shuffled(), scores: start.scores,
                                     number: start.number, levels: start.levels, dealer: (start.dealer + 1) % 3,
                                     previous: [], customRules: start.customRules)
                    self = try Deal(start: next)
                    return
                }
                let winner = (start.dealer + table.bids.firstIndex(of: high)!) % 3
                table.landlord = winner
                table.stake = high
                table.bottom = kitty
                hands[winner] += kitty
                kitty = []
                table.turn = winner
                table.stage = .climb
            } else { table.turn = (seat + 1) % 3 }
        case .chooseTrump(let suit): table.trump = suit; table.stage = .bury
        case .bury(let cards):
            kitty = cards
            hands[seat].removeAll(where: cards.contains)
            table.stage = .trick
        case .play(let cards), .declare(let cards, _):
            hands[seat].removeAll(where: cards.contains)
            plays[seat] += 1
            table.counts[seat] = hands[seat].count
            if table.stage == .trick { playTrick(cards, by: seat) }
            else if case .declare(_, let play) = move { climb(cards, by: seat, declared: play) }
            else { climb(cards, by: seat) }
        case .pass: climb([], by: seat)
        case .arrange(let cards):
            layouts.append(Play(seat: seat, cards: cards))
            table.order.append(seat)
            table.turn = (seat + 1) % hands.count
            if layouts.count == hands.count { scoreLayouts() }
        case .peek, .fold, .raise, .compare, .follow: flower(move, by: seat)
        }
        table.counts = hands.map(\.count)
    }

    mutating func finish(_ changes: [Int]) {
        table.stage = .finished
        table.changes = changes
        table.scores = zip(table.scores, changes).map(+)
    }

    public mutating func startNewSeries() {
        // The room also calls this hook when it first fills its empty seats.
        if table.finished {
            // Keep the settled result intact for its original players.
            resetSeries = true
            return
        }
        // A live takeover starts its series with this hand. Keep its cards,
        // level and turn intact and carry the new result through rematch.
        start.number = 1
        table.number = 1
        start.scores = Array(repeating: 0, count: hands.count)
        table.scores = start.scores
    }

    public func nextRound() throws -> Deal {
        guard table.finished else { throw CardError.invalidPlay }
        if resetSeries { return try Deal(table.variant, seats: hands.count, rules: table.rules) }
        let previous = table.order.count == hands.count ? table.order : []
        // Save the opener with the new deal so old hands still replay from their original seat.
        let dealer = switch table.variant {
        case .tractor, .guandan: table.dealer
        case .shangyou: previous.last ?? table.dealer
        default: (table.dealer + 1) % hands.count
        }
        return try Deal(start: Start(variant: table.variant, deck: start.deck.shuffled(),
                                     scores: table.scores, number: table.number + 1, levels: table.levels,
                                     dealer: dealer, previous: previous, customRules: start.customRules))
    }

    enum CodingKeys: CodingKey { case start, customStart, actions, resetSeries }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        // A legacy build must not silently replay a customized hand as standard.
        try c.encode(start, forKey: start.customRules == nil ? .start : .customStart)
        try c.encode(actions, forKey: .actions)
        try c.encode(resetSeries, forKey: .resetSeries)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let custom = c.contains(.customStart)
        let saved = try c.decode(Start.self, forKey: custom ? .customStart : .start)
        guard c.contains(.start) != custom, custom == (saved.customRules != nil),
              saved.customRules != .standard else { throw CardError.invalidDeal }
        try self.init(start: saved)
        let moves = try c.decode([CardAction].self, forKey: .actions)
        guard moves.count <= 1024 else { throw CardError.invalidDeal }
        for move in moves {
            try apply(move, by: table.turn)
            guard !actions.isEmpty else { throw CardError.invalidDeal }
        }
        if try c.decode(Bool.self, forKey: .resetSeries) { startNewSeries() }
    }
}
