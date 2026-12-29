/// Each step is public information. Ranks of casualties never enter the replay stream.
struct JunqiStep: Equatable, Codable, Sendable {
    let event: JunqiEvent
    var flipped: JunqiPiece?
    var flags: [Int] = []
}

public struct JunqiView: Equatable, Codable, Sendable {
    public let variant: JunqiVariant
    public let startingSeat: Int
    public private(set) var viewer: Int?
    public private(set) var pieces: [JunqiPiece?]
    public internal(set) var result: JunqiResult?
    private var deployments = 0
    private var opening: [JunqiPiece?]
    private var history: [JunqiStep] = []

    public var board: JunqiBoard { JunqiBoard(variant: variant) }
    public var seatCount: Int { variant.seatCount }
    public var moveCount: Int { history.count }
    public var lastMove: JunqiEvent? {
        history.last?.event ?? (deployments > 0 ? .deployed : nil)
    }
    public var deploying: Bool { result == nil && !ready }
    public var turn: Int? {
        result == nil ? (startingSeat + deployments + moveCount) % seatCount : nil
    }

    private var ready: Bool { variant == .flip || deployments == seatCount }

    init(variant: JunqiVariant, startingSeat: Int) {
        self.variant = variant
        self.startingSeat = startingSeat
        let geometry = JunqiBoard(variant: variant)
        var position = Array<JunqiPiece?>(repeating: nil, count: geometry.rows * geometry.columns)
        if variant == .flip {
            for seat in 0..<variant.seatCount {
                for point in geometry.home(for: seat) {
                    position[point] = JunqiPiece(owner: nil, rank: nil)
                }
            }
        }
        opening = position
        pieces = position
    }

    mutating func deploy(_ ranks: [JunqiRank], for seat: Int) {
        for (point, rank) in zip(board.home(for: seat), ranks) {
            pieces[point] = JunqiPiece(owner: seat, rank: rank)
        }
        opening = pieces
        deployments += 1
    }

    private func seesRanks(of owner: Int) -> Bool {
        if ready && variant == .open { return true }
        guard let viewer else { return false }
        return owner == viewer || (ready && variant == .teamOpen && owner % 2 == viewer % 2)
    }

    /// Mask both the replay's opening and today's board independently. Public events
    /// reveal only what became visible on the turn in question.
    func projected(for seat: Int?) -> Self {
        var copy = self
        copy.viewer = seat.flatMap { (0..<seatCount).contains($0) ? $0 : nil }
        guard variant != .flip, !(ready && variant == .open) else { return copy }
        func mask(_ piece: JunqiPiece?) -> JunqiPiece? {
            guard let owner = piece?.owner else { return nil }
            if copy.seesRanks(of: owner) { return piece }
            return JunqiPiece(owner: owner, rank: nil)
        }
        copy.opening = opening.map(mask)
        copy.pieces = pieces.map(mask)
        for step in history {
            for flag in step.flags where pieces[flag]?.rank == .flag {
                copy.pieces[flag] = pieces[flag]
            }
        }
        return copy
    }

    public func targets(from start: Int) -> [Int] {
        guard let viewer, viewer == turn, !deploying else { return [] }
        return board.targets(from: start, for: viewer, pieces: pieces)
    }

    public func canFlip(_ point: Int) -> Bool {
        guard let viewer, viewer == turn else { return false }
        return isCovered(point)
    }

    func isCovered(_ point: Int) -> Bool {
        guard variant == .flip, pieces.indices.contains(point), let piece = pieces[point] else { return false }
        return piece.owner == nil
    }

    /// Look only at public movement, never the concealed ranks.
    func reversedRecentMove(from: Int, to: Int) -> Bool {
        history.suffix(seatCount * 2).contains { step in
            if case .moved(let start, let target, _) = step.event {
                return start == to && target == from
            }
            return false
        }
    }

    func canPlay(_ seat: Int) -> Bool {
        canPlay(seat, on: pieces)
    }

    func canPlay(_ seat: Int, on pieces: [JunqiPiece?]) -> Bool {
        if variant == .flip && pieces.contains(where: { $0 != nil && $0?.owner == nil }) { return true }
        let geometry = board
        return geometry.points.contains { point in
            pieces[point]?.owner == seat && !geometry.targets(from: point, for: seat, pieces: pieces).isEmpty
        }
    }

    mutating func append(_ step: JunqiStep) {
        history.append(step)
        apply(step)
    }

    private mutating func apply(_ step: JunqiStep) {
        switch step.event {
        case .flipped(let point):
            pieces[point] = step.flipped
        case .moved(let from, let to, let battle):
            JunqiBattle.apply(battle, from: from, to: to, on: &pieces)
            for point in step.flags {
                pieces[point] = JunqiPiece(owner: pieces[point]?.owner, rank: .flag)
            }
        case .deployed, .resigned: break
        }
    }

    /// Move zero is the opening position. A replay never carries later turns or revelations.
    public func replay(at count: Int) -> JunqiView? {
        guard !deploying, (0...moveCount).contains(count) else { return nil }
        if count == moveCount { return self }
        var copy = self
        copy.pieces = opening
        copy.history = []
        copy.result = nil
        for step in history.prefix(count) {
            copy.append(step)
        }
        return copy
    }
}

extension JunqiView {
    // Transmit only the redacted opening and public events. Rebuild today's pieces
    // and reject malformed coordinates before any replay or display can use them.
    private enum CodingKeys: CodingKey { case variant, startingSeat, viewer, deployments, opening, history, result }

    public init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        self.init(variant: try data.decode(JunqiVariant.self, forKey: .variant),
                  startingSeat: try data.decode(Int.self, forKey: .startingSeat))
        viewer = try data.decodeIfPresent(Int.self, forKey: .viewer)
        deployments = try data.decode(Int.self, forKey: .deployments)
        let position = try data.decode([JunqiPiece?].self, forKey: .opening)
        guard (0..<seatCount).contains(startingSeat),
              viewer.map({ (0..<seatCount).contains($0) }) ?? true,
              validOpening(position) else {
            throw DecodingError.dataCorruptedError(forKey: .opening, in: data, debugDescription: "Invalid view")
        }
        pieces = position
        opening = position
        var steps = try data.nestedUnkeyedContainer(forKey: .history)
        while !steps.isAtEnd {
            let step = try steps.decode(JunqiStep.self)
            guard moveCount < JunqiGame.movesPerSeat * seatCount, accepts(step) else {
                throw DecodingError.dataCorruptedError(in: steps, debugDescription: "Invalid replay event")
            }
            append(step)
        }
        result = try data.decodeIfPresent(JunqiResult.self, forKey: .result)
        if case .win(let seat) = result, !(0..<seatCount).contains(seat) {
            throw DecodingError.dataCorruptedError(forKey: .result, in: data, debugDescription: "Invalid winner")
        }
    }

    private func validOpening(_ position: [JunqiPiece?]) -> Bool {
        guard position.count == pieces.count else { return false }
        if variant == .flip { return deployments == 0 && position == pieces }
        guard (0...seatCount).contains(deployments),
              position.compactMap({ $0 }).count == 25 * deployments else { return false }
        for offset in 0..<deployments {
            let owner = (startingSeat + offset) % seatCount
            let home = board.home(for: owner)
            guard home.allSatisfy({ position[$0]?.owner == owner }) else { return false }
            let ranks = home.compactMap { position[$0]?.rank }
            guard seesRanks(of: owner) ? board.valid(ranks, for: owner) : ranks.isEmpty else { return false }
        }
        return true
    }

    /// Guests can check event shape and public occupancy. Combat itself is host-only.
    private func accepts(_ step: JunqiStep) -> Bool {
        switch step.event {
        case .deployed: return false
        case .resigned(let seat): return seat == turn && step.flags.isEmpty && step.flipped == nil
        case .flipped(let point):
            guard variant == .flip, pieces.indices.contains(point), let piece = pieces[point],
                  let owner = step.flipped?.owner, step.flipped?.rank != nil else { return false }
            return piece.owner == nil && (0..<seatCount).contains(owner) && step.flags.isEmpty
        case .moved(let from, let to, let battle):
            guard ready, step.flipped == nil, pieces.indices.contains(from), pieces[from]?.owner == turn,
                  board.points.contains(to), (pieces[to] != nil) == (battle != nil) else { return false }
            if let defender = pieces[to] {
                guard let owner = defender.owner, let turn, owner % 2 != turn % 2 else { return false }
            }
            return step.flags.isEmpty || (variant != .flip && battle != nil && step.flags.count <= 2
                && step.flags.allSatisfy { board.headquarters.contains($0) && pieces[$0] != nil })
        }
    }
}

extension JunqiView {
    /// Each army has one immobile flag. An attack that didn't end the
    /// game rules out that headquarters, even if its owner retakes it.
    func flagCandidates() -> [[Int]] {
        let geometry = board
        var attacked = Set<Int>()
        for step in history {
            if case .moved(_, let to, _) = step.event, geometry.headquarters.contains(to) {
                attacked.insert(to)
            }
        }
        return (0..<seatCount).map { owner in
            let homes = geometry.home(for: owner).prefix(5).filter(geometry.headquarters.contains)
            if let flag = homes.first(where: { pieces[$0]?.rank == .flag }) { return [flag] }
            return homes.filter { pieces[$0]?.owner == owner && !attacked.contains($0) }
        }
    }

    /// Track possibilities from this player's masked opening and public
    /// events. Surviving a battle rules out ranks that could not survive it.
    /// Retain duplicates so ranks with several pieces keep their frequency.
    func possibleRanks() -> [[JunqiRank]] {
        let geometry = board
        var options = [[JunqiRank]](repeating: [], count: pieces.count)
        for point in geometry.points {
            guard let piece = opening[point], let owner = piece.owner else { continue }
            if let known = piece.rank {
                options[point] = [known]
                continue
            }
            let home = geometry.home(for: owner)
            options[point] = JunqiRank.armySet.filter { rank in
                switch rank {
                case .flag: geometry.headquarters.contains(point)
                case .mine: home.prefix(10).contains(point)
                case .bomb: !home.suffix(5).contains(point)
                default: true
                }
            }
        }
        // Reconstruct occupancy before each public move. A railway detour can
        // identify an engineer even if both endpoints are on the same line.
        var past = self
        past.pieces = opening
        for step in history {
            defer { past.apply(step) }
            guard case .moved(let from, let to, let battle) = step.event else { continue }
            var moving = options[from].filter(\.mobile)
            if moving.contains(.engineer), moving.contains(where: { $0 != .engineer }),
               let owner = past.pieces[from]?.owner {
                var ordinary = past.pieces
                ordinary[from] = JunqiPiece(owner: owner, rank: .platoon)
                if !geometry.targets(from: from, for: owner, pieces: ordinary).contains(to) {
                    moving = moving.filter { $0 == .engineer }
                }
            }
            let defender = options[to]
            options[from] = []
            switch battle {
            case .attackerWins:
                options[to] = moving.filter { rank in
                    defender.contains { JunqiBattle.resolve(rank, against: $0) == .attackerWins }
                }
            case .defenderWins:
                options[to] = defender.filter { rank in
                    moving.contains { JunqiBattle.resolve($0, against: rank) == .defenderWins }
                }
            case .bothRemoved: options[to] = []
            default: options[to] = moving
            }
            for point in step.flags {
                guard let owner = past.pieces[point]?.owner else { continue }
                // A flag reveal announces the loss of this army's only
                // commander. Do not eliminate ranks in the other armies.
                for p in geometry.points where past.pieces[p]?.owner == owner && p != to {
                    options[p].removeAll { $0 == .flag || $0 == .commander }
                }
                options[point] = [.flag]
            }
        }
        for locations in flagCandidates() where locations.count == 1 {
            options[locations[0]] = [.flag]
        }
        return options
    }
}

extension JunqiView {
    /// Flipped pieces stay known after an exchange. Keep duplicate ranks so
    /// a uniformly shuffled deal gives each remaining piece the same weight.
    func unflippedRanks(for owner: Int) -> [JunqiRank] {
        guard variant == .flip else { return [] }
        var ranks = JunqiRank.armySet
        for step in history {
            if let piece = step.flipped, piece.owner == owner, let rank = piece.rank,
               let i = ranks.firstIndex(of: rank) {
                ranks.remove(at: i)
            }
        }
        return ranks
    }

    /// Supply one legal completion of the public record for the simulator.
    /// The order of unobserved cards carries no information about the host.
    func flipSimulation() -> JunqiSimulator? {
        guard variant == .flip, let viewer, viewer == turn else { return nil }
        var known = [Int: JunqiPiece]()
        for step in history {
            if case let .flipped(point) = step.event { known[point] = step.flipped }
        }
        var unseen = (0..<2).flatMap { owner in
            unflippedRanks(for: owner).map { JunqiPiece(owner: owner, rank: $0) }
        }.makeIterator()
        let deck = (board.home(for: 0) + board.home(for: 1)).compactMap { known[$0] ?? unseen.next() }
        return simulation(deck: deck)
    }
}

extension JunqiView {
    // The duel solver has no access to the host or the opposing projection.
    func hiddenArmy() -> HiddenArmy? {
        guard variant == .hidden, let viewer, viewer == turn, !deploying else { return nil }
        return HiddenArmy(enemy: 1 - viewer, board: board, opening: opening, history: history)
    }

    /// Prior for positional value only. Advancing and winning a battle
    /// makes a strong unit more plausible. Never remove a legal rank or
    /// discount a terminal outcome on the basis of that preference.
    func activity(of enemy: Int) -> [(position: Int, intensity: Int)] {
        var moved = Array(repeating: 0, count: pieces.count)
        for step in history {
            guard case let .moved(p, t, battle) = step.event else { continue }
            if battle == nil || battle == .attackerWins { moved[t] = max(moved[p], battle == nil ? 1 : 2) }
            if battle == .bothRemoved { moved[t] = 0 }
            moved[p] = 0
        }
        return board.points.compactMap { p in
            moved[p] > 0 && pieces[p]?.owner == enemy ? (p, moved[p]) : nil
        }
    }

    // The heat notice can check whether a route is available again without
    // knowing the rank at its origin or asking the computer to pick a move.
    var hasRepeatableQuietRoute: Bool {
        guard let turn else { return false }
        for step in history.suffix(32).reversed() {
            guard case let .moved(from, to, nil) = step.event else { break }
            guard pieces[from]?.owner == turn, pieces[to] == nil else { continue }
            // Test the broadest public reach. Even an engineer cannot
            // repeat a blocked route. Never inspect the opponent's rank.
            var publicBoard = pieces
            publicBoard[from] = JunqiPiece(owner: turn, rank: .engineer)
            if board.targets(from: from, for: turn, pieces: publicBoard).contains(to) { return true }
        }
        return false
    }

    var quietMoveCount: Int {
        var count = 0
        for step in history.reversed() {
            guard case .moved(_, _, nil) = step.event else { break }
            count += 1
        }
        return count
    }

    /// Count repeated quiet routes only within the current material balance.
    func repeatedRoute(from: Int, to: Int, lookback: Int = 32) -> Int {
        var count = 0
        for step in history.suffix(lookback).reversed() {
            guard case let .moved(a, b, battle) = step.event, battle == nil else { break }
            if a == from && b == to { count += 1 }
        }
        return count
    }
}

extension JunqiView {
    func teamArmies() -> [HiddenArmy]? {
        guard seatCount == 4 else { return nil }
        return deploymentEvidence()?.armies
    }

    func deploymentEvidence() -> DeploymentEvidence? {
        guard variant == .hidden || variant == .teamHidden || variant == .teamOpen,
              let viewer, viewer == turn, ready else { return nil }
        return DeploymentEvidence(seats: seatCount, board: board, opening: opening, history: history)
    }
}

extension JunqiView {
    /// Reconstruct a branch from a proposed full deal and only this player's
    /// observations. Armies are in deployment order starting at startingSeat.
    /// Replay the moves, never the recorded outcomes. The projection check
    /// covers the opening, every battle, disclosures, reveals and final result.
    func simulation(armies: [[JunqiRank]] = [], deck: [JunqiPiece] = []) -> JunqiSimulator? {
        guard ready, armies.count == deployments,
              var branch = JunqiSimulator(variant: variant, startingSeat: startingSeat, deck: deck) else {
            return nil
        }
        for ranks in armies {
            guard let seat = branch.turn, branch.play(.deploy(ranks), by: seat) else { return nil }
        }
        for step in history {
            let action: JunqiMove
            switch step.event {
            case .deployed: return nil
            case .resigned: action = .resign
            case .flipped(let p): action = .flip(p)
            case .moved(let from, let to, _): action = .move(from: from, to: to)
            }
            guard let seat = branch.turn, branch.play(action, by: seat) else { return nil }
        }
        return branch.view(for: viewer) == self ? branch : nil
    }

    /// Open is the only deployment variant with a public opening for
    /// both armies. Reconstruct exclusively from that recorded view.
    func openSimulation() -> JunqiSimulator? {
        guard variant == .open, let viewer, viewer == turn, ready else { return nil }
        let armies = (0..<2).map { i in
            board.home(for: (startingSeat + i) % 2).compactMap { opening[$0]?.rank }
        }
        return simulation(armies: armies)
    }
}
