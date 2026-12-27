import BoardKit

public typealias ChessDifficulty = BoardDifficulty

extension BoardDifficulty {
    fileprivate var depth: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard, .expert: 3
        }
    }
}

extension ChessGame {
    /// Deterministic, local practice opponent. Calling this does not advance the game.
    public func computerMove(difficulty: ChessDifficulty = .medium) -> ChessMove? {
        guard turn != nil else { return nil }
        var candidate = self
        return candidate.search(depth: difficulty.depth, level: difficulty, alpha: -100_000, beta: 100_000).move
    }

    private mutating func search(depth: Int, level: ChessDifficulty, alpha: Int, beta: Int) -> (score: Int, move: ChessMove?) {
        if outcome == .draw { return (0, nil) }
        if winner != nil { return (-90_000 - depth, nil) }
        guard depth > 0 else { return (evaluate(), nil) }

        // Search promotions and valuable captures early to prune losing replies.
        let ordered = legalMoves.map { move in
            let captured = piece(at: move.to)?.kind.value ?? 0
            let cost = captured == 0 ? 0 : piece(at: move.from)?.kind.value ?? 0
            return (move, (move.promotion?.value ?? 0) + 10 * captured - cost)
        }.sorted { $0.1 > $1.1 }
        var best = alpha
        var choice: ChessMove?
        for (move, _) in ordered {
            let captured = piece(at: move.to)
            let enPassant = depth == 1 && level == .expert && move.to == enPassantTarget
                && piece(at: move.from)?.kind == .pawn
            playLegalMove(move)
            var score = -search(depth: depth - 1, level: level, alpha: -beta, beta: -best).score
            if depth == 1, outcome == .playing, level == .easy {
                // Price immediate material threats without searching quiet replies.
                var risk = 0
                for attack in legalMoves {
                    guard let victim = piece(at: attack.to), victim.kind.value > risk else { continue }
                    let defended = current.advancing(attack).legalMoves.contains { $0.to == attack.to }
                    let trade = defended ? (piece(at: attack.from)?.kind.value ?? 0) / 2 : 0
                    risk = max(risk, victim.kind.value - trade)
                }
                score -= risk
            }
            if depth == 1, outcome == .playing, level == .medium || level == .expert,
               captured != nil || enPassant,
               legalMoves.contains(where: { $0.to == move.to }) {
                // Medium estimates recaptures at two plies. Expert does so at three,
                // including equal trades, en passant and the promoted piece's full value.
                score -= piece(at: move.to)?.kind.value ?? 0
            }
            if depth == 1, level == .hard, outcome == .playing,
               let captured, captured.kind != .queen, piece(at: move.to)?.kind == .queen,
               legalMoves.contains(where: { $0.to == move.to }) {
                // A queen raid at the search horizon may invite a recapture.
                // Discount the risk by half a pawn without assuming the exchange is forced.
                score -= ChessKind.pawn.value / 2
            }
            undo()
            if score > best {
                best = score
                choice = move
            }
            if best >= beta { break }
        }
        return (best, choice)
    }

    private func evaluate() -> Int {
        let position = current
        var result = position.inCheck ? -20 : 0
        for index in position.cells.indices {
            guard let piece = position.cells[index] else { continue }
            let file = index % 8, row = index / 8
            let center = min(file, 7 - file) + min(row, 7 - row)
            let rank = abs(row - piece.side.homeRow)
            let bonus: Int
            switch piece.kind {
            case .pawn: bonus = rank * rank + 2 * center
            case .knight, .bishop: bonus = 5 * center
            case .king: bonus = rank == 0 && (file == 2 || file == 6) ? 30 : -rank * 3
            case .rook, .queen: bonus = center
            }
            let value = piece.kind.value + bonus
            result += piece.side == position.side ? value : -value
        }
        return result
    }
}

private extension ChessKind {
    var value: Int {
        switch self {
        case .king: 0
        case .queen: 900
        case .rook: 500
        case .bishop: 330
        case .knight: 320
        case .pawn: 100
        }
    }
}
