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

/// Open and Flip share the visible search. In Flip the final two cards
/// are searched as chance outcomes. Earlier reveals use the public inventory.
struct JunqiTactics {
    private static let flipHorizon = 3
    private let view: JunqiView
    private let board: JunqiBoard
    private let flip: JunqiFlip?
    private let budget: PracticeBudget
    private let horizon: Int
    private var remaining: Int
    private var choice: JunqiMove?
    private var checkOpenReplies: Bool { view.variant == .open && horizon <= 2 }

    init(view: JunqiView, budget: PracticeBudget = PracticeBudget(), depthLimit: Int = 4) {
        self.view = view
        self.budget = budget
        // Unknown flips quickly make a long principal variation unreliable.
        horizon = view.variant == .flip ? Self.flipHorizon : depthLimit
        board = view.board
        flip = JunqiFlip(view: view, board: board, budget: budget)
        remaining = budget.limit(2000)
    }

    private struct Option {
        let from, to, gain, priority: Int
        let battle: JunqiBattle?
        var move: JunqiMove { .move(from: from, to: to) }
    }

    mutating func choose(for seat: Int) -> JunqiMove? {
        for depth in 1...horizon {
            guard let score = search(view.pieces, seat, depth, 0, 0, -200_000, 200_000) else { break }
            if abs(score) >= 90_000 { break }
        }
        if Task.isCancelled { return nil }
        // If time expired before generating moves, the Open practice
        // fallback still needs Medium's immediate-loss check.
        return choice ?? view.positionalMove(difficulty: checkOpenReplies ? .medium : .expert)
    }

    private mutating func search(_ pieces: [JunqiPiece?], _ seat: Int, _ depth: Int, _ ply: Int,
                                 _ balance: Int, _ alpha: Int, _ beta: Int,
                                 last: (point: Int, piece: JunqiPiece)? = nil) -> Int? {
        guard remaining > 0, !budget.shouldStop else { return nil }
        remaining -= 1
        let flipping = view.variant == .flip
        // In Flip a camp bonus must never favor an earlier forced loss.
        // Cancel accumulated gains just as for a draw, leaving only the
        // result and the number of plies to the win or loss.
        let offset = flipping ? balance : 0
        let turnsLeft = view.seatCount * JunqiGame.movesPerSeat - view.moveCount - ply
        if turnsLeft <= 0 || (depth <= -2 && turnsLeft > 1) {
            // Immobilization takes precedence over both the move limit
            // and the evaluation cutoff. A draw cancels accumulated gains.
            guard view.canPlay(seat, on: pieces) else { return ply * 100 - 100_000 - offset }
            return turnsLeft <= 0 ? -balance : 0
        }
        let quietSearch = depth <= 0 && turnsLeft > 1
        let enemy = 1 - seat
        let flag = pieces.firstIndex(of: JunqiPiece(owner: enemy, rank: .flag))
        let ownFlag = pieces.firstIndex(of: JunqiPiece(owner: seat, rank: .flag))
        let columns = board.columns
        func distance(_ i: Int, _ goal: Int) -> Int {
            abs(i / columns - goal / columns) + abs(i % columns - goal % columns)
        }
        func exposed(_ position: [JunqiPiece?]) -> Bool {
            guard let ownFlag else { return false }
            return board.points.contains { p in
                position[p]?.owner == enemy && board.mayReach(from: p, to: ownFlag)
                    && board.targets(from: p, for: enemy, pieces: position).contains(ownFlag)
            }
        }
        var campWin: JunqiMove?
        var moves = [Option]()
        var coveredCount = 0
        var canMove = false
        for from in board.points {
            guard let unit = pieces[from] else { continue }
            if unit.owner == nil { coveredCount += 1; continue }
            guard unit.owner == seat, let rank = unit.rank, rank.mobile else { continue }
            for to in board.targets(from: from, for: seat, pieces: pieces) {
                canMove = true
                let victim = pieces[to]?.rank
                // Check before pruning quiet moves or limiting replies. A
                // camp cannot be captured, and a direct link to the flag
                // (including a diagonal) cannot be blocked. The opponent
                // can still take our flag first, including via a vacated rail.
                if flipping, turnsLeft >= 3, campWin == nil, let flag,
                   board.camps.contains(to), board.mayReach(from: to, to: flag) {
                    var next = pieces
                    JunqiBattle.apply(nil, from: from, to: to, on: &next)
                    if board.targets(from: to, for: seat, pieces: next).contains(flag), !exposed(next) {
                        campWin = .move(from: from, to: to)
                    }
                }
                if quietSearch && victim == nil { continue }
                let battle = victim.map { JunqiBattle.resolve(rank, against: $0) }
                if battle == .flagCaptured {
                    if ply == 0 { choice = .move(from: from, to: to) }
                    return 100_000 - ply * 100 - offset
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
                       }) { gain += 2500 }
                }
                if flipping && ply == 0 && battle == nil && flag == nil {
                    // Cover more concealed positions before spending a turn
                    // on a reveal. A nearby flag can then be taken promptly.
                    gain += 55 * (coveredNeighbors(to) - coveredNeighbors(from))
                }
                if ply == 0 && view.reversedRecentMove(from: from, to: to) { gain -= 70 }
                if ply == 0, !flipping, horizon <= 2, battle == nil {
                    // Short Open searches cannot see a long circuit. Discount
                    // quiet routes since the last exchange, without pruning
                    // a repeated move that may be the only flag defense.
                    let repeats = view.repeatedRoute(from: from, to: to, lookback: view.moveCount)
                    gain -= 70 * min(4, repeats)
                }
                let hint = ply == 0 && choice == .move(from: from, to: to) ? 10_000 : 0
                moves.append(Option(from: from, to: to, gain: gain,
                                    priority: gain + material / 3 + hint, battle: battle))
            }
        }

        // Immediate captures above still take precedence.
        if let campWin {
            if ply == 0 { choice = campWin }
            return 100_000 - (ply + 2) * 100 - offset
        }
        // A quiet move still prevents immobilization in a capture-only search.
        if coveredCount == 0 && !canMove { return ply * 100 - 100_000 - offset }
        // With at least two pieces still covered a final move always leaves
        // another possible flip. Only a flag capture (handled above) can win.
        if ply > 0 && turnsLeft == 1 && coveredCount >= 2 { return -balance }
        if ply == 0, checkOpenReplies, turnsLeft > 1 {
            // Hard drops quiet replies and Expert limits the reply list.
            // Even a low-value trade can remove the last mobile piece.
            let safe = moves.filter {
                !view.losesInOpen(from: $0.from, to: $0.to, battle: $0.battle, for: seat)
            }
            if !safe.isEmpty {
                moves = safe
                // A later iteration may expire. Keep the completed choice.
                if choice == nil { choice = safe.first?.move }
            }
        }
        var best = quietSearch ? max(0, alpha) : alpha
        if best >= beta { return best }
        var decision: JunqiMove?
        var deferredFlip: Int?
        // When a visible attacker can take our flag, no reveal can
        // remove it. At the root search only actual escapes when possible.
        var skipReveal = false
        if flipping && ply == 0 && exposed(pieces) {
            let safe = moves.filter { move in
                var position = pieces
                JunqiBattle.apply(move.battle, from: move.from, to: move.to, on: &position)
                return !exposed(position)
            }
            if !safe.isEmpty {
                if choice == nil { choice = safe[0].move }
                moves = safe
            }
            // If every move loses next turn, prefer a counterattack to a
            // reveal. The other player may miss the capture. Keep reveals
            // available when there are no moves or the game ends this turn.
            skipReveal = !moves.isEmpty && turnsLeft > 1
        }
        if !quietSearch, coveredCount == 2, !skipReveal, let pair = flip?.pair {
            // Evaluate both possible cards *before* comparing stations.
            // Each reveal is public, so the opponent knows the last card.
            // A bound for one branch cannot prune the other branch.
            for i in 0...1 {
                var sum = 0
                for j in 0...1 {
                    var next = pieces
                    next[pair.points[i]] = pair.cards[j]
                    let lastCard = (pair.points[1 - i], pair.cards[1 - j])
                    guard let reply = search(next, enemy, depth - 1, ply + 1, -balance,
                                             -200_000, 200_000, last: lastCard) else { return nil }
                    sum -= reply
                }
                if sum / 2 > best {
                    best = sum / 2
                    decision = .flip(pair.points[i])
                }
                if best >= beta { return best }
            }
        } else if !quietSearch && coveredCount > 0 && !skipReveal {
            // Evaluate the opportunity cost of flipping before assuming a quiet
            // move is free. An unrevealed flag can be anywhere in Flip.
            let gain = (flag == nil ? 0 : -60) + (ownFlag == nil ? 0 : 10)
                + (ply == 0 ? flip?.value ?? 0 : 0)
            var next = pieces
            if let last {
                next[last.point] = last.piece
            } else if coveredCount == 1, let flip, let piece = flip.knownPiece {
                next[flip.point] = piece
            }
            guard let reply = search(next, enemy, depth - 1, ply + 1, -balance - gain, gain - beta, gain - best) else { return nil }
            // The final ply is searched even at the usual depth cutoff.
            let nearLimit = turnsLeft <= Self.flipHorizon + 1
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
        moves.sort { $0.priority > $1.priority }
        for candidate in moves.prefix(ply == 0 || turnsLeft == 1 ? moves.count : (depth > 0 ? 9 : 4)) {
            if quietSearch && candidate.gain <= best { continue }
            var next = pieces
            JunqiBattle.apply(candidate.battle, from: candidate.from, to: candidate.to, on: &next)
            let gain = candidate.gain
            guard let reply = search(next, enemy, depth - 1, ply + 1, -balance - gain,
                                     gain - beta, gain - best, last: last) else { return nil }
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
