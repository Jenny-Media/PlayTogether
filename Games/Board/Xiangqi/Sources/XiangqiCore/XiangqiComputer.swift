import BoardKit

extension XiangqiGame {
    /// Score legal replies in stable rank/file order. A forced win outranks material.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> XiangqiMove? {
        guard let side = turn else { return nil }
        if difficulty == .ultimate { return ultimateMove(nodes: 40_000) }
        var best: XiangqiMove?
        var bestScore = Int.min
        for move in legalMoves {
            var next = self
            guard next.play(move, by: side) else { continue }
            if next.winner == side { return move }
            let score: Int
            if next.winner != nil {
                score = -100_000
            } else if next.outcome == .draw {
                score = 0
            } else {
                let capture = piece(at: move.to)?.kind.value ?? 0
                let advance = side.forward * (move.to.row - move.from.row)
                let centrality = abs(move.from.column - 4) - abs(move.to.column - 4)
                let development = piece(at: move.from)?.kind == .general ? -10 : min(advance, 2) + centrality
                let activity = difficulty == .expert ? activityChange(move, next: next) : 0
                let value = capture + development + (next.inCheck ? 15 : 0) + activity
                let reply: Int
                if difficulty == .easy {
                    // Beginners notice a hanging mover, but can miss threats elsewhere.
                    reply = next.legalMoves.contains { $0.to == move.to }
                        ? (piece(at: move.from)?.kind.value ?? 0) / 2 : 0
                } else {
                    reply = next.exchangeRisk(difficulty, moveValue: value)
                }
                score = value - reply
            }
            if score > bestScore {
                bestScore = score
                best = move
            }
        }
        return best
    }

    private func activityChange(_ move: XiangqiMove, next: Self) -> Int {
        // A repeated check can lose the game. Prefer a fresh line if material is equal.
        let repetition = next.hasPriorOccurrence ? 40 : 0
        switch piece(at: move.from)?.kind {
        case .chariot, .horse, .cannon:
            let change = next.current.mobility(from: move.to) - current.mobility(from: move.from)
            return 2 * change - repetition
        default:
            return -repetition
        }
    }

    // Hard examines the opponent's captures and our best legal recapture.
    // A defended piece can be worth offering for a more valuable attacker.
    private func exchangeRisk(_ difficulty: BoardDifficulty, moveValue: Int) -> Int {
        // After giving check, the opponent must respond. Expert credits only the
        // material we can still win after their best evasion, even on another square.
        let forcing = difficulty == .expert && inCheck
        var risk = difficulty == .expert ? -90_000 : 0
        var line = self
        for reply in legalMoves {
            let cost = piece(at: reply.to)?.kind.value ?? 0
            if difficulty == .hard || difficulty == .expert {
                // Even a quiet move or a small capture can end the game.
                let response: XiangqiPosition
                if difficulty == .expert {
                    // An evasion can adjudicate a perpetual check or chase.
                    // Resolve it with history before crediting another capture.
                    guard line.play(reply, by: current.side) else { continue }
                    defer { _ = line.undo() }
                    if let winner = line.winner {
                        if winner == current.side { return 90_000 }
                        continue
                    }
                    if line.outcome == .draw {
                        risk = max(risk, moveValue)
                        continue
                    }
                    if !forcing { risk = max(0, risk) }
                    response = line.current
                } else {
                    guard let next = current.after(reply) else { continue }
                    if !next.hasLegalMove { return 90_000 }
                    response = next
                }
                guard cost > risk else { continue }
                let gain: Int
                if forcing {
                    gain = response.bestCaptureGain
                } else {
                    let attacker = piece(at: reply.from)?.kind.value ?? 0
                    gain = response.legalMoves.contains { $0.to == reply.to } ? attacker : 0
                }
                risk = max(risk, cost - gain)
            } else {
                risk = max(risk, cost)
            }
        }
        return risk
    }
}

private extension XiangqiPosition {
    var bestCaptureGain: Int {
        var gain = 0
        for move in legalMoves {
            guard let target = piece(at: move.to), target.kind.value > gain,
                  let next = after(move) else { continue }
            let exposed = next.legalMoves.contains { $0.to == move.to }
            let cost = exposed ? (piece(at: move.from)?.kind.value ?? 0) : 0
            gain = max(gain, target.kind.value - cost)
        }
        return gain
    }
}

private extension XiangqiKind {
    var value: Int {
        switch self {
        case .general: 10_000
        case .chariot: 900
        case .cannon: 450
        case .horse: 400
        case .elephant, .advisor: 200
        case .soldier: 100
        }
    }
}

extension XiangqiGame {
    func ultimateMove(nodes: Int) -> XiangqiMove? {
        var search = TacticalSearch(XiangqiAnalysis(game: self), nodes: nodes)
        return search.choose()
    }
}

private struct XiangqiAnalysis: TacticalBoard {
    var game: XiangqiGame
    var position: XiangqiPosition { game.current }
    var inCheck: Bool { game.inCheck }
    var result: Int? {
        if game.turn != nil { return nil }
        guard let winner = game.winner else { return 0 }
        return winner == position.side ? 1 : -1
    }

    func moves(capturesOnly: Bool) -> [XiangqiMove] {
        position.moves(capturesOnly: capturesOnly)
    }

    mutating func make(_ move: XiangqiMove) { _ = game.play(move, by: position.side) }
    mutating func unmake() { _ = game.undo() }

    func priority(_ move: XiangqiMove) -> Int {
        guard let target = game.piece(at: move.to) else { return 0 }
        return 16 * target.kind.value - min(900, game.piece(at: move.from)?.kind.value ?? 0)
    }

    var evaluation: Int {
        let board = position
        var total = 0
        for i in board.cells.indices {
            guard let piece = board.cells[i] else { continue }
            let file = 4 - abs(i % 9 - 4)
            let rank = piece.side == .red ? 9 - i / 9 : i / 9
            var value = piece.kind.value
            switch piece.kind {
            case .soldier:
                value += rank >= 5 ? 55 + 10 * file + (rank == 9 ? -60 : 4 * rank) : 4 * rank
            case .horse:
                value += 8 * file + 9 * min(rank, 9 - rank) - (rank == 0 ? 22 : 0)
            case .chariot:
                value += 4 * file + (rank > 0 ? 20 : 0) + (rank == 8 ? 20 : 0)
            case .cannon:
                value += 4 * file + (file == 4 ? 15 : 0)
            case .general:
                value += 12 * file - 25 * rank
            case .elephant, .advisor:
                value += 3 * file
            }
            total += board.side == piece.side ? value : -value
        }
        return total
    }
}
