import BoardKit

public typealias ChessDifficulty = BoardDifficulty

extension BoardDifficulty {
    fileprivate var depth: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard, .expert, .ultimate: 3
        }
    }
}

extension ChessGame {
    /// Deterministic, local practice opponent. Calling this does not advance the game.
    public func computerMove(difficulty: ChessDifficulty = .medium) -> ChessMove? {
        guard turn != nil else { return nil }
        if difficulty == .ultimate {
            var search = TacticalSearch(ChessAnalysis(game: self), nodes: 48_000)
            return search.choose()
        }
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
        // Give the learner a chance to recover once Easy has a clear lead.
        // Measure it before the move so a tempting capture cannot trigger it.
        let relaxed = level == .easy && materialLead >= 4 * ChessKind.pawn.value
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
                score -= relaxed ? risk * 15 / 100 : risk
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

    private var materialLead: Int {
        let position = current
        return position.cells.reduce(0) { total, piece in
            guard let piece else { return total }
            return total + (piece.side == position.side ? piece.kind.value : -piece.kind.value)
        }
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

private struct ChessAnalysis: TacticalBoard {
    var game: ChessGame
    var position: ChessPosition { game.current }
    var inCheck: Bool { game.inCheck }
    var result: Int? {
        if game.turn != nil { return nil }
        guard let winner = game.winner else { return 0 }
        return winner == position.side ? 1 : -1
    }

    func moves(capturesOnly: Bool) -> [ChessMove] {
        position.moves(capturesOnly: capturesOnly)
    }

    mutating func make(_ move: ChessMove) { game.playLegalMove(move) }
    mutating func unmake() { _ = game.undo() }

    func priority(_ move: ChessMove) -> Int {
        let mover = game.piece(at: move.from)?.kind
        let victim = game.piece(at: move.to)?.kind.value
            ?? (mover == .pawn && move.to == game.enPassantTarget ? 100 : 0)
        let gain = victim + (move.promotion?.value ?? 0)
        return gain > 0 ? gain * 16 - (mover?.value ?? 0) : 0
    }

    var evaluation: Int {
        let board = position
        var total = 0, force = 0, bishops = 0
        var kings = 0, shelter = 0
        var whiteFiles: UInt16 = 0, blackFiles: UInt16 = 0
        for i in board.cells.indices {
            guard let piece = board.cells[i] else { continue }
            let column = i % 8, row = i / 8, rank = abs(row - piece.side.homeRow)
            let file = min(column, 7 - column), center = file + min(row, 7 - row)
            let sign = piece.side == .white ? 1 : -1
            var value = piece.kind.value
            switch piece.kind {
            case .pawn:
                let bit = UInt16(1) << column
                if (piece.side == .white ? whiteFiles : blackFiles) & bit != 0 { value -= 16 }
                if piece.side == .white { whiteFiles |= bit } else { blackFiles |= bit }
                value += rank * rank + 3 * center + (rank >= 3 && file == 3 ? 14 : 0)
                if rank == 6 { value += 55 }
            case .knight:
                force += 1
                value += 9 * center - (rank == 0 ? 14 : 0)
            case .bishop:
                force += 1
                bishops += sign
                value += 5 * center - (rank == 0 ? 10 : 0)
            case .rook:
                force += 2
                value += 2 * file + (rank == 6 ? 24 : 0)
            case .queen:
                force += 4
                value += 2 * center
            case .king:
                kings += sign * center
                shelter += sign * (rank == 0 && [1, 2, 6].contains(column) ? 38 : -rank * 15)
            }
            total += sign * value
        }
        if abs(bishops) >= 2 { total += bishops.signum() * 30 }
        total += force <= 8 ? 11 * kings : shelter
        return board.side == .white ? total : -total
    }
}
