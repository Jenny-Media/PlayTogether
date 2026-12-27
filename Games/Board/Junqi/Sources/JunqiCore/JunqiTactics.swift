import BoardKit

extension JunqiRank {
    var material: Int {
        switch self {
        case .flag: 100_000
        case .commander: 1100
        case .army: 770
        case .bomb: 490
        case .mine: 145
        case .engineer: 260
        default: 60 + strength * strength * 9
        }
    }
}

/// Open and Flip use visible-piece exchanges. A face-down piece stays
/// face down throughout the search. Revealing one is an option to spend
/// the turn, valued by which player controls its approach.
struct JunqiTactics {
    private let view: JunqiView
    private let board: JunqiBoard
    private let budget = PracticeBudget()
    private var remaining: Int
    private var choice: JunqiMove?

    init(view: JunqiView) {
        self.view = view
        board = view.board
        remaining = budget.limit(2000)
    }

    private struct Option {
        let from, to, gain, priority: Int
        let battle: JunqiBattle?
        var move: JunqiMove { .move(from: from, to: to) }
    }

    mutating func choose(for seat: Int) -> JunqiMove? {
        // Unknown flips quickly make a long principal variation unreliable.
        let horizon = view.variant == .flip ? 3 : 4
        for depth in 1...horizon {
            guard let score = search(view.pieces, seat, depth, 0, -200_000, 200_000) else { break }
            if abs(score) >= 90_000 { break }
        }
        if Task.isCancelled { return nil }
        return choice ?? view.computerMove(difficulty: .expert)
    }

    private mutating func search(_ pieces: [JunqiPiece?], _ seat: Int, _ depth: Int, _ ply: Int,
                                 _ alpha: Int, _ beta: Int) -> Int? {
        guard remaining > 0, !budget.shouldStop else { return nil }
        remaining -= 1
        if depth <= -2 { return 0 }
        let enemy = 1 - seat
        let flag = pieces.firstIndex(of: JunqiPiece(owner: enemy, rank: .flag))
        let ownFlag = pieces.firstIndex(of: JunqiPiece(owner: seat, rank: .flag))
        let columns = board.columns
        func distance(_ i: Int, _ goal: Int) -> Int {
            abs(i / columns - goal / columns) + abs(i % columns - goal % columns)
        }
        let flipping = view.variant == .flip
        var moves = [Option]()
        var covered = [Int]()
        for from in board.points {
            guard let unit = pieces[from] else { continue }
            if unit.owner == nil { covered.append(from); continue }
            guard unit.owner == seat, let rank = unit.rank, rank.mobile else { continue }
            for to in board.targets(from: from, for: seat, pieces: pieces) {
                let victim = pieces[to]?.rank
                if depth <= 0 && victim == nil { continue }
                let battle = victim.map { JunqiBattle.resolve(rank, against: $0) }
                if battle == .flagCaptured {
                    if ply == 0 { choice = .move(from: from, to: to) }
                    return 100_000 - ply * 100
                }
                let material = victim?.material ?? 0
                var gain = 0
                switch battle {
                case .attackerWins: gain = material
                case .bothRemoved: gain = material - rank.material
                case .defenderWins: gain = -rank.material
                default: break
                }
                if battle == .attackerWins || battle == nil {
                    if board.headquarters.contains(to) { gain -= rank.material * 3 / 4 }
                    if board.camps.contains(to) { gain += 20 }
                    if board.camps.contains(from) { gain -= 15 }
                    if let flag {
                        let after = distance(to, flag)
                        gain += 12 * (distance(from, flag) - after)
                        if after == 1 { gain += flipping ? 800 : 90 }
                    }
                    if let ownFlag, distance(to, ownFlag) == 1 { gain += 12 }
                }
                if flipping && ply == 0 && battle == nil {
                    // Cover more concealed positions before spending a turn
                    // on a reveal. A nearby flag can then be taken promptly.
                    gain += 55 * (coveredNeighbors(to) - coveredNeighbors(from))
                }
                if ply == 0 && view.reversedRecentMove(from: from, to: to) { gain -= 70 }
                let hint = ply == 0 && choice == .move(from: from, to: to) ? 10_000 : 0
                moves.append(Option(from: from, to: to, gain: gain,
                                    priority: gain + material / 3 + hint, battle: battle))
            }
        }

        var best = depth <= 0 ? max(0, alpha) : alpha
        if best >= beta { return best }
        var decision: JunqiMove?
        if depth > 0 && !covered.isEmpty {
            // Evaluate the opportunity cost of flipping before assuming a quiet
            // move is free. An unrevealed flag can be anywhere in Flip.
            let gain = (flag == nil ? 0 : -40) + (ownFlag == nil ? 0 : 60)
            guard let reply = search(pieces, enemy, depth - 1, ply + 1, gain - beta, gain - best) else { return nil }
            if gain - reply > best {
                best = gain - reply
                if ply == 0 { decision = .flip(reveal(covered, seat: seat)) }
            }
            if best >= beta { return best }
        }
        if depth > 0 && covered.isEmpty && moves.isEmpty { return ply * 100 - 100_000 }
        moves.sort { $0.priority > $1.priority }
        for candidate in moves.prefix(ply == 0 ? moves.count : (depth > 0 ? 9 : 4)) {
            if depth <= 0 && candidate.gain <= best { continue }
            var next = pieces
            next[candidate.from] = nil
            switch candidate.battle {
            case .bothRemoved: next[candidate.to] = nil
            case .defenderWins: break
            default: next[candidate.to] = pieces[candidate.from]
            }
            let gain = candidate.gain
            guard let reply = search(next, enemy, depth - 1, ply + 1, gain - beta, gain - best) else { return nil }
            if gain - reply > best {
                best = gain - reply
                decision = candidate.move
            }
            if best >= beta { break }
        }
        if ply == 0 { choice = decision }
        return best
    }

    private func coveredNeighbors(_ point: Int) -> Int {
        board.links.count { link in
            (link.from == point && view.canFlip(link.to)) || (link.to == point && view.canFlip(link.from))
        }
    }

    private func reveal(_ covered: [Int], seat: Int) -> Int {
        var control = [Int](repeating: 0, count: view.pieces.count)
        // Count railway attacks as well as local roads by testing a neutral
        // possible occupant. No knowledge about the deck is needed.
        for point in covered {
            var projected = view.pieces
            for player in [seat, 1 - seat] {
                projected[point] = JunqiPiece(owner: 1 - player, rank: .platoon)
                for p in board.points where projected[p]?.owner == player {
                    if board.targets(from: p, for: player, pieces: projected).contains(point) {
                        control[point] += player == seat ? 40 : -200
                    }
                }
            }
            // Prefer space to move if the reveal is friendly.
            for link in board.links where link.from == point || link.to == point {
                let neighbor = link.from == point ? link.to : link.from
                if view.pieces[neighbor] == nil { control[point] += 15 }
                if view.canFlip(neighbor) { control[point] -= 8 }
            }
            if board.headquarters.contains(point) { control[point] -= 15 }
            projected[point] = JunqiPiece(owner: 1 - seat, rank: .engineer)
            if board.targets(from: point, for: 1 - seat, pieces: projected).contains(where: {
                projected[$0]?.rank == .flag
            }) { control[point] -= 3000 }
        }
        return covered.max { control[$0] < control[$1] }!
    }
}
