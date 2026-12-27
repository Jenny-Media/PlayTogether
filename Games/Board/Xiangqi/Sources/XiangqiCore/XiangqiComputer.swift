import BoardKit

extension XiangqiGame {
    /// Score legal replies in stable rank/file order. A forced win outranks material.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> XiangqiMove? {
        guard let side = turn else { return nil }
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
                let reply: Int
                if difficulty == .easy {
                    // Beginners notice a hanging mover, but can miss threats elsewhere.
                    reply = next.legalMoves.contains { $0.to == move.to }
                        ? (piece(at: move.from)?.kind.value ?? 0) / 2 : 0
                } else {
                    reply = next.exchangeRisk(difficulty)
                }
                let advance = side.forward * (move.to.row - move.from.row)
                let centrality = abs(move.from.column - 4) - abs(move.to.column - 4)
                let development = piece(at: move.from)?.kind == .general ? -10 : min(advance, 2) + centrality
                let activity = difficulty == .expert ? activityChange(move, next: next) : 0
                score = capture - reply + development + (next.inCheck ? 15 : 0) + activity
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
    private func exchangeRisk(_ difficulty: BoardDifficulty) -> Int {
        // After giving check, the opponent must respond. Expert credits only the
        // material we can still win after their best evasion, even on another square.
        let forcing = difficulty == .expert && inCheck
        var risk = forcing ? -90_000 : 0
        for reply in legalMoves {
            let cost = piece(at: reply.to)?.kind.value ?? 0
            if difficulty == .hard || difficulty == .expert {
                // Even a quiet move or a small capture can end the game.
                guard let response = current.after(reply) else { continue }
                if !response.hasLegalMove { return 90_000 }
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
