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

/// Open and Flip use visible-piece exchanges. Unknown flips spend a turn
/// without guessing a rank. The final piece can be deduced from public play.
struct JunqiTactics {
    private static let flipHorizon = 3
    private let view: JunqiView
    private let board: JunqiBoard
    private let flip: JunqiFlip?
    private let budget = PracticeBudget()
    private var remaining: Int
    private var choice: JunqiMove?

    init(view: JunqiView) {
        self.view = view
        board = view.board
        flip = JunqiFlip(view: view, board: board)
        remaining = budget.limit(2000)
    }

    private struct Option {
        let from, to, gain, priority: Int
        let battle: JunqiBattle?
        var move: JunqiMove { .move(from: from, to: to) }
    }

    mutating func choose(for seat: Int) -> JunqiMove? {
        // Unknown flips quickly make a long principal variation unreliable.
        let horizon = view.variant == .flip ? Self.flipHorizon : 4
        for depth in 1...horizon {
            guard let score = search(view.pieces, seat, depth, 0, 0, -200_000, 200_000) else { break }
            if abs(score) >= 90_000 { break }
        }
        if Task.isCancelled { return nil }
        return choice ?? view.computerMove(difficulty: .expert)
    }

    private mutating func search(_ pieces: [JunqiPiece?], _ seat: Int, _ depth: Int, _ ply: Int,
                                 _ balance: Int, _ alpha: Int, _ beta: Int) -> Int? {
        guard remaining > 0, !budget.shouldStop else { return nil }
        remaining -= 1
        let turnsLeft = view.seatCount * JunqiGame.movesPerSeat - view.moveCount - ply
        if turnsLeft <= 0 {
            // Flag captures are resolved by the parent. Immobilization also
            // beats the move limit. A draw cancels all accumulated gains.
            return view.canPlay(seat, on: pieces) ? -balance : ply * 100 - 100_000
        }
        if depth <= -2 && turnsLeft > 1 { return 0 }
        let quietSearch = depth <= 0 && turnsLeft > 1
        let enemy = 1 - seat
        let flag = pieces.firstIndex(of: JunqiPiece(owner: enemy, rank: .flag))
        let ownFlag = pieces.firstIndex(of: JunqiPiece(owner: seat, rank: .flag))
        let columns = board.columns
        func distance(_ i: Int, _ goal: Int) -> Int {
            abs(i / columns - goal / columns) + abs(i % columns - goal % columns)
        }
        let flipping = view.variant == .flip
        var moves = [Option]()
        var coveredCount = 0
        for from in board.points {
            guard let unit = pieces[from] else { continue }
            if unit.owner == nil { coveredCount += 1; continue }
            guard unit.owner == seat, let rank = unit.rank, rank.mobile else { continue }
            for to in board.targets(from: from, for: seat, pieces: pieces) {
                let victim = pieces[to]?.rank
                if quietSearch && victim == nil { continue }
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
                    if board.camps.contains(to) { gain += flipping ? 60 : 20 }
                    if board.camps.contains(from) { gain -= flipping ? 40 : 15 }
                    if let flag {
                        let after = distance(to, flag)
                        gain += 12 * (distance(from, flag) - after)
                        // At the root, check the actual route after moving,
                        // including diagonals, vacated rails and locked HQs.
                        if flipping && ply == 0 {
                            var position = pieces
                            position[to] = pieces[from]
                            position[from] = nil
                            if board.targets(from: to, for: seat, pieces: position).contains(flag) {
                                gain += 1000
                            }
                        } else if after == 1 { gain += flipping ? 800 : 90 }
                    }
                    if let ownFlag, distance(to, ownFlag) == 1 { gain += 12 }
                    if flipping && ply == 0, let ownFlag, board.camps.contains(to),
                       board.links.contains(where: {
                           ($0.from == to && $0.to == ownFlag) || ($0.to == to && $0.from == ownFlag)
                       }) { gain += 150 }
                }
                if flipping && ply == 0 && battle == nil && flag == nil {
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

        // With at least two pieces still covered a final move always leaves
        // another possible flip. Only a flag capture (handled above) can win.
        if ply > 0 && turnsLeft == 1 && coveredCount >= 2 { return -balance }
        var best = quietSearch ? max(0, alpha) : alpha
        if best >= beta { return best }
        var decision: JunqiMove?
        var deferredFlip: Int?
        if !quietSearch && coveredCount > 0 {
            // Evaluate the opportunity cost of flipping before assuming a quiet
            // move is free. An unrevealed flag can be anywhere in Flip.
            let gain = (flag == nil ? 0 : -60) + (ownFlag == nil ? 0 : 10)
                + (ply == 0 ? flip?.value ?? 0 : 0)
            var next = pieces
            // The final ply is searched even at the usual depth cutoff.
            let nearLimit = turnsLeft <= Self.flipHorizon + 1
            if nearLimit && coveredCount == 1, let flip {
                // The final piece is determined entirely by public reveals.
                for owner in 0...1 {
                    if let rank = view.unflippedRanks(for: owner).first {
                        next[flip.point] = JunqiPiece(owner: owner, rank: rank)
                    }
                }
            }
            guard let reply = search(next, enemy, depth - 1, ply + 1, -balance - gain, gain - beta, gain - best) else { return nil }
            if nearLimit && turnsLeft > 1 && coveredCount > 1 {
                // A reveal could expose the flag or uncover an attacker.
                // Search visible moves without using an uncertain draw as
                // a pruning bound, and give them priority on ties.
                deferredFlip = gain - reply
            } else if gain - reply > best {
                best = gain - reply
                if ply == 0, let flip { decision = .flip(flip.point) }
            }
            if best >= beta { return best }
        }
        if !quietSearch && coveredCount == 0 && moves.isEmpty { return ply * 100 - 100_000 }
        moves.sort { $0.priority > $1.priority }
        for candidate in moves.prefix(ply == 0 || turnsLeft == 1 ? moves.count : (depth > 0 ? 9 : 4)) {
            if quietSearch && candidate.gain <= best { continue }
            var next = pieces
            next[candidate.from] = nil
            switch candidate.battle {
            case .bothRemoved: next[candidate.to] = nil
            case .defenderWins: break
            default: next[candidate.to] = pieces[candidate.from]
            }
            let gain = candidate.gain
            guard let reply = search(next, enemy, depth - 1, ply + 1, -balance - gain, gain - beta, gain - best) else { return nil }
            if gain - reply > best {
                best = gain - reply
                decision = candidate.move
            }
            if best >= beta { break }
        }
        if let deferredFlip, deferredFlip > best {
            best = deferredFlip
            if ply == 0, let flip { decision = .flip(flip.point) }
        }
        if ply == 0 { choice = decision }
        return best
    }

    private func coveredNeighbors(_ point: Int) -> Int {
        board.links.count { link in
            (link.from == point && view.canFlip(link.to)) || (link.to == point && view.canFlip(link.from))
        }
    }
}
