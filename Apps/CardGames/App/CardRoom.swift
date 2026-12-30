import BigTwoCore
import CardKit
import ChineseCards
import PlayTogetherKit

// Retain the original Big Two wire cases and save keys.
enum CardMove: Codable, Equatable, Sendable {
    case play([PlayingCard]), pass, action(CardAction)

    init(_ move: BigTwoMove) {
        switch move {
        case .pass: self = .pass
        case .play(let cards): self = .play(cards)
        }
    }
}

struct CardPosition: Codable, Equatable, Sendable {
    let visible: BigTwoView?
    let player: PlayerView?
    let humanCount: Int

    var counts: [Int] { visible?.counts ?? player?.table.counts ?? [] }
    var seat: Int? {
        if let player { return player.table.finished ? nil : player.table.turn }
        return visible?.turn
    }
    var handNumber: Int { visible?.handNumber ?? player?.table.number ?? 0 }
    var moveCount: Int { visible?.moveCount ?? player?.table.step ?? 0 }
    var canAct: Bool { visible?.canAct ?? player?.canAct ?? false }
    var game: CardTitle { CardTitle(player?.table.variant) }

    var setup: TableSetup {
        TableSetup(game: game, seats: counts.count, people: humanCount,
                   rules: player?.table.rules ?? (visible?.lowAce == true ? .lowAce : .standard))
    }

    func computerMove() -> CardMove? {
        if let player { return player.suggestion().map(CardMove.action) }
        return visible?.computerMove().map(CardMove.init)
    }
}

struct CardMatch: RoomGame, Equatable {
    private(set) var board: BigTwoGame?
    private(set) var deal: Deal?
    let humanCount: Int

    init(humanCount: Int = 4) {
        self.humanCount = min(4, max(1, humanCount))
        board = BigTwoGame()
    }

    init(setup: TableSetup) throws {
        guard setup.game.rulesets.contains(setup.rules), setup.game.range.contains(setup.seats), (1...setup.seats).contains(setup.people) else {
            throw RoomError.invalidConfiguration
        }
        humanCount = setup.people
        if let variant = setup.game.variant {
            deal = try Deal(variant, seats: setup.seats, rules: setup.rules)
        } else {
            board = BigTwoGame(lowAce: setup.rules == .lowAce)
        }
    }

    #if DEBUG
    #if targetEnvironment(simulator)
    init(landlordReplySeed: UInt64) throws {
        humanCount = 1
        var round = try Deal(.landlord, seats: 3, seed: landlordReplySeed)
        try round.apply(.bid(0), by: 0)
        try round.apply(.bid(3), by: 1)
        guard let high = round.view(for: 1).hand.last else { throw CardError.invalidDeal }
        try round.apply(.play([high]), by: 1)
        try round.apply(.pass, by: 2)
        deal = round
    }

    init(fourPlayerPractice variant: Variant, seed: UInt64) throws {
        humanCount = 1
        deal = try Deal(variant, seats: 4, seed: seed)
    }
    #endif

    init(practice deal: Deal) {
        humanCount = 1
        self.deal = deal
    }

    init(practiceSeed: UInt64) {
        humanCount = 1
        board = BigTwoGame(seed: practiceSeed)
    }
    #endif

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        humanCount = try fields.decode(Int.self, forKey: .humanCount)
        board = try fields.decodeIfPresent(BigTwoGame.self, forKey: .board)
        deal = try fields.decodeIfPresent(Deal.self, forKey: .deal)
        guard (board == nil) != (deal == nil), (1...seatCount).contains(humanCount) else {
            throw RoomError.invalidConfiguration
        }
    }

    var seatCount: Int { deal?.table.counts.count ?? 4 }
    var setup: TableSetup {
        TableSetup(game: CardTitle(deal?.table.variant), seats: seatCount, people: humanCount,
                   rules: deal?.table.rules ?? (board?.lowAce == true ? .lowAce : .standard))
    }
    var lobbyRulesID: String? { setup.game.id + "." + setup.rules.rawValue }
    var advertisedTitle: String { setup.advertisement }
    var lobbyTitle: String? { advertisedTitle }
    var canEnableLobbyComputers: Bool { board != nil && humanCount == 4 }
    var turn: RoomTurn {
        if let deal { return deal.table.finished ? .finished : .player(deal.table.turn) }
        return board?.turn.map(RoomTurn.player) ?? .finished
    }

    func view(for seat: Int) -> CardPosition {
        CardPosition(visible: board?.view(for: seat), player: deal?.view(for: seat), humanCount: humanCount)
    }

    mutating func apply(_ move: CardMove, by seat: Int) throws {
        switch move {
        case .action(let action):
            guard deal != nil else { throw CardError.invalidPlay }
            try deal?.apply(action, by: seat)
        case .play(let cards):
            guard board?.play(.play(cards), by: seat) == true else { throw CardError.invalidPlay }
        case .pass:
            guard board?.play(.pass, by: seat) == true else { throw CardError.invalidPlay }
        }
    }

    mutating func changeLobbyOccupant(at seat: Int) throws {
        // No player has seen this rematch. Drop the previous group's dealer,
        // levels and automatic tribute together, keeping the room's rules.
        if seat < humanCount, let deal, deal.table.number > 1 {
            self.deal = try Deal(deal.table.variant, seats: seatCount, rules: deal.table.rules)
        } else {
            cancelOffers(involving: seat)
        }
    }

    mutating func cancelOffers(involving seat: Int) {
        board?.startNewSeries()
        if seat < humanCount { deal?.startNewSeries() }
    }

    func nextRound() throws -> CardMatch {
        guard turn == .finished else { throw RoomError.notReady }
        var next = self
        next.board = board?.nextRound()
        next.deal = try deal?.nextRound()
        return next
    }

    static func room(host: String, humanCount: Int, computerName: String) throws -> GameRoom<CardMatch> {
        try room(host: host, setup: TableSetup(people: humanCount), computerName: computerName)
    }

    static func room(host: String, setup: TableSetup, computerName: String) throws -> GameRoom<CardMatch> {
        guard setup.people >= 2 else { throw RoomError.invalidConfiguration }
        let match = try CardMatch(setup: setup)
        var room = try GameRoom(game: match, hostName: host, allowsComputers: true)
        for seat in setup.people..<setup.seats {
            try room.addComputer(at: seat, name: "\(computerName) \(seat - setup.people + 1)")
        }
        return room
    }
}

typealias CardSession = NearbyRoomSession<CardMatch>

extension CardSession {
    static func forCards(recovery: NearbyHostRecovery? = nil) -> CardSession {
        CardSession(service: CardInvite.service, gameID: "big-two.4", hostRecovery: recovery,
                    features: [CardSession.ruleReviewFeature], additionalGameIDs: Set(TableSetup.available.map(\.advertisement)), advertisedGame: { $0.advertisedTitle })
    }

    func submitCardComputer(_ move: CardMove, at seat: Int, revision: Int) throws {
        guard let room = hostRoom else { throw NearbyRoomError.unavailable }
        guard room.revision == revision else { throw RoomError.staleRevision }
        try submitComputer(move, at: seat)
    }
}
