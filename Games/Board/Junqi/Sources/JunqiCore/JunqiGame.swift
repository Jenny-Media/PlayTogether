import BoardKit

/// Host state. Keep this value on the host. Send each player only view(for:).
public struct JunqiGame: Equatable, Codable, Sendable {
    public static let movesPerSeat = JunqiSimulator.movesPerSeat
    static let flipArmy = JunqiSimulator.flipArmy

    private var simulator: JunqiSimulator
    private var actions: [JunqiMove] = []

    public var variant: JunqiVariant { simulator.variant }
    public var seatCount: Int { variant.seatCount }
    public var startingSeat: Int { simulator.startingSeat }
    public var turn: Int? { simulator.turn }
    public var deploying: Bool { simulator.deploying }
    public var moveCount: Int { simulator.moveCount }
    public var result: JunqiResult? { simulator.result }

    public init(variant: JunqiVariant = .flip, startingSeat: Int = 0) {
        var rng = SystemRandomNumberGenerator()
        self.init(variant: variant, startingSeat: startingSeat, using: &rng)
    }

    /// Supply a generator to reproduce a deal without exposing the hidden deck.
    public init<R: RandomNumberGenerator>(variant: JunqiVariant = .flip, startingSeat: Int = 0, using rng: inout R) {
        self.init(variant: variant, startingSeat: startingSeat,
                  deck: variant == .flip ? Self.flipArmy.shuffled(using: &rng) : [])
    }

    // Guaranteed by the shuffled army constructor. Untrusted saves use the
    // failable simulator initializer directly and replay each action below.
    init(variant: JunqiVariant, startingSeat: Int, deck: [JunqiPiece]) {
        let seat = (0..<variant.seatCount).contains(startingSeat) ? startingSeat : 0
        guard let initial = JunqiSimulator(variant: variant, startingSeat: seat, deck: deck) else {
            preconditionFailure("Invalid Junqi deal")
        }
        simulator = initial
    }

    public func view(for seat: Int?) -> JunqiView {
        simulator.view(for: seat)
    }

    public func nextRound() -> Self {
        Self(variant: variant, startingSeat: (startingSeat + 1) % seatCount)
    }

    @discardableResult
    public mutating func play(_ move: JunqiMove, by seat: Int) -> Bool {
        guard simulator.play(move, by: seat) else { return false }
        actions.append(move)
        return true
    }

    public func computerMove(difficulty: BoardDifficulty = .medium) -> JunqiMove? {
        guard let turn else { return nil }
        return view(for: turn).computerMove(difficulty: difficulty)
    }

    private enum CodingKeys: CodingKey { case variant, startingSeat, deck, actions }

    public func encode(to encoder: Encoder) throws {
        var data = encoder.container(keyedBy: CodingKeys.self)
        try data.encode(variant, forKey: .variant)
        try data.encode(startingSeat, forKey: .startingSeat)
        try data.encode(simulator.deck, forKey: .deck)
        try data.encode(actions, forKey: .actions)
    }

    /// Revalidate the shuffled army, deployment constraints and turn log on host recovery.
    public init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        let variant = try data.decode(JunqiVariant.self, forKey: .variant)
        let seat = try data.decode(Int.self, forKey: .startingSeat)
        guard (0..<variant.seatCount).contains(seat) else {
            throw DecodingError.dataCorruptedError(forKey: .startingSeat, in: data, debugDescription: "Invalid opener")
        }
        let deck = try data.decode([JunqiPiece].self, forKey: .deck)
        guard let initial = JunqiSimulator(variant: variant, startingSeat: seat, deck: deck) else {
            throw DecodingError.dataCorruptedError(forKey: .deck, in: data, debugDescription: "Invalid armies")
        }
        simulator = initial
        var actions = try data.nestedUnkeyedContainer(forKey: .actions)
        while !actions.isAtEnd {
            let action = try actions.decode(JunqiMove.self)
            guard let turn, play(action, by: turn) else {
                throw DecodingError.dataCorruptedError(in: actions, debugDescription: "Invalid move")
            }
        }
    }
}

/// One concrete deal, used by both the host and independent hypothetical
/// branches. Copy before play to fork. No host action log or random draws.
/// The host's instance stays private. A search supplies its own deal.
struct JunqiSimulator: Equatable, Sendable {
    static let movesPerSeat = 120
    static let flipArmy: [JunqiPiece] = [0, 1].flatMap { owner in
        JunqiRank.armySet.map { JunqiPiece(owner: owner, rank: $0) }
    }

    private var state: JunqiView
    fileprivate var deck: [JunqiPiece] // The host save encoder and local Flip branches only.

    var variant: JunqiVariant { state.variant }
    var seatCount: Int { variant.seatCount }
    var startingSeat: Int { state.startingSeat }
    var turn: Int? { state.turn }
    var deploying: Bool { state.deploying }
    var moveCount: Int { state.moveCount }
    var result: JunqiResult? { state.result }

    private static let inventory = Dictionary(grouping: flipArmy, by: { $0 }).mapValues(\.count)

    init?(variant: JunqiVariant, startingSeat: Int, deck: [JunqiPiece] = []) {
        guard (0..<variant.seatCount).contains(startingSeat) else { return nil }
        if variant == .flip {
            guard deck.count == Self.flipArmy.count,
                  Dictionary(grouping: deck, by: { $0 }).mapValues(\.count) == Self.inventory else { return nil }
        } else if !deck.isEmpty {
            return nil
        }
        state = JunqiView(variant: variant, startingSeat: startingSeat)
        self.deck = deck
    }

    func view(for seat: Int?) -> JunqiView {
        state.projected(for: seat)
    }

    /// All board actions for the current player in board order. Resignation
    /// and whole-army setup are separate commands, validated by play.
    var legalPlays: [JunqiMove] {
        guard let seat = turn, !deploying else { return [] }
        let board = state.board
        var moves = [JunqiMove]()
        for p in board.points {
            if state.isCovered(p) {
                moves.append(.flip(p))
            } else if state.pieces[p]?.owner == seat {
                for t in board.targets(from: p, for: seat, pieces: state.pieces) {
                    moves.append(.move(from: p, to: t))
                }
            }
        }
        return moves
    }

    @discardableResult
    mutating func play(_ move: JunqiMove, by seat: Int) -> Bool {
        guard turn == seat else { return false }
        switch move {
        case .deploy(let ranks):
            guard deploying, state.board.valid(ranks, for: seat) else { return false }
            state.deploy(ranks, for: seat)
        case .resign:
            state.append(JunqiStep(event: .resigned(seat)))
            state.result = .win((seat + 1) % seatCount)
        case .flip(let point):
            guard state.isCovered(point),
                  let index = (state.board.home(for: 0) + state.board.home(for: 1)).firstIndex(of: point),
                  deck.indices.contains(index) else { return false }
            state.append(JunqiStep(event: .flipped(point), flipped: deck[index]))
        case .move(let from, let to):
            guard !deploying, state.board.targets(from: from, for: seat, pieces: state.pieces).contains(to),
                  let attacker = state.pieces[from]?.rank else { return false }
            let defender = state.pieces[to]
            let battle = defender?.rank.map { JunqiBattle.resolve(attacker, against: $0) }
            var step = JunqiStep(event: .moved(from: from, to: to, battle: battle))
            if variant != .flip {
                if attacker == .commander && (battle == .defenderWins || battle == .bothRemoved) {
                    revealFlag(of: seat, in: &step)
                }
                if let defender, defender.rank == .commander, let owner = defender.owner,
                   battle == .attackerWins || battle == .bothRemoved {
                    revealFlag(of: owner, in: &step)
                }
            }
            state.append(step)
            if battle == .flagCaptured { state.result = .win(seat) }
        }
        if !deploying, let next = turn {
            if !state.canPlay(next) {
                state.result = .win((next + 1) % seatCount)
            } else if moveCount >= seatCount * Self.movesPerSeat {
                state.result = .draw
            }
        }
        return true
    }

    private func revealFlag(of owner: Int, in step: inout JunqiStep) {
        if let flag = state.pieces.firstIndex(of: JunqiPiece(owner: owner, rank: .flag)) {
            step.flags.append(flag)
        }
    }
}

/// A public Flip position has many possible decks. The search must supply
/// an outcome for every reveal, including the final card. It cannot play
/// a default assignment or inspect the order of the underlying deck.
struct FlipPosition {
    struct Outcome: Equatable {
        let piece: JunqiPiece
        var copies: Int
    }

    private static let board = JunqiBoard(variant: .flip)
    private static let points = board.home(for: 0) + board.home(for: 1)
    private var branch: JunqiSimulator
    private(set) var outcomes = [Outcome]()
    private(set) var count = 0
    var view: JunqiView { branch.view(for: branch.turn) }
    var moves: [JunqiMove] { branch.legalPlays }

    init?(view: JunqiView) {
        guard let initial = view.flipSimulation() else { return nil }
        branch = initial
        for owner in 0..<2 {
            for rank in view.unflippedRanks(for: owner) {
                let piece = JunqiPiece(owner: owner, rank: rank)
                if outcomes.last?.piece == piece {
                    outcomes[outcomes.count - 1].copies += 1
                } else {
                    outcomes.append(Outcome(piece: piece, copies: 1))
                }
                count += 1
            }
        }
    }

    func playing(_ move: JunqiMove, revealing card: JunqiPiece? = nil) -> Self? {
        guard let seat = branch.turn else { return nil }
        var child = self
        switch move {
        case .flip(let point):
            let visible = view
            guard let card, visible.canFlip(point),
                  let slot = Self.points.firstIndex(of: point),
                  let index = outcomes.firstIndex(where: { $0.piece == card }),
                  let source = Self.points.indices.first(where: {
                      branch.deck[$0] == card && visible.canFlip(Self.points[$0])
                  }) else { return nil }
            // Concealed pieces cannot move or be captured. Swapping two
            // concealed slots preserves every observation up to this turn.
            child.branch.deck.swapAt(slot, source)
            child.outcomes[index].copies -= 1
            if child.outcomes[index].copies == 0 { child.outcomes.remove(at: index) }
            child.count -= 1
        case .move:
            guard card == nil else { return nil }
        case .deploy, .resign: return nil
        }
        guard child.branch.play(move, by: seat) else { return nil }
        return child
    }
}
