import BoardKit
import ChessCore
import GoCore
import GomokuCore
import JunqiCore
import StarCore
import XiangqiCore

/// Deliberately small, independent rules of thumb. No search, hidden state,
/// shipped AI scores or knowledge of which opponent the player faces.
extension Generator {
    private mutating func best<T>(_ choices: [T], by score: (T) -> Int) -> T? {
        var value = Int.min, tied = [T]()
        for choice in choices {
            let v = score(choice)
            if v > value { tied.removeAll(keepingCapacity: true); value = v }
            if v == value { tied.append(choice) }
        }
        guard !tied.isEmpty else { return nil }
        return tied[Int(next() % UInt64(tied.count))]
    }

    mutating func simple(_ game: ChessGame) -> ChessMove? {
        let values: [ChessKind: Int] = [.pawn: 1, .knight: 3, .bishop: 3, .rook: 5, .queen: 9]
        return best(game.legalMoves) { move in
            // A legal en passant capture lands on an empty square.
            let enPassant = move.to == game.enPassantTarget && game.piece(at: move.from)?.kind == .pawn
            let taken = game.piece(at: move.to).map { values[$0.kind, default: 0] } ?? (enPassant ? 1 : 0)
            let advance = (game.turn == .white ? -1 : 1) * (move.to.row - move.from.row)
            return 20 * (taken + (move.promotion == .queen ? 8 : 0)) + (advance > 0 ? 1 : 0)
        }
    }

    mutating func simple(_ game: XiangqiGame) -> XiangqiMove? {
        let values: [XiangqiKind: Int] = [.soldier: 1, .advisor: 2, .elephant: 2, .horse: 4,
                                          .cannon: 4, .chariot: 9, .general: 100]
        return best(game.legalMoves) { move in
            let taken = game.piece(at: move.to).map { values[$0.kind, default: 0] } ?? 0
            let advance = (game.turn == .red ? -1 : 1) * (move.to.row - move.from.row)
            return 20 * taken + (advance > 0 ? 1 : 0)
        }
    }

    mutating func simple(_ game: GomokuGame) -> GomokuPoint? {
        guard let side = game.turn else { return nil }
        let width = GomokuGame.size
        if game.moves.isEmpty { return GomokuPoint(row: width / 2, column: width / 2) }
        let points = (0..<(width * width)).map { GomokuPoint(row: $0 / width, column: $0 % width) }
        return best(points.filter(game.canPlace)) { p in
            var score = 0
            for (dr, dc) in [(0, 1), (1, 0), (1, 1), (1, -1)] {
                for color in [side, side.opponent] {
                    var length = 0
                    for sign in [-1, 1] {
                        for step in 1...4 {
                            let point = GomokuPoint(row: p.row + dr * step * sign, column: p.column + dc * step * sign)
                            guard game.stone(at: point) == color else { break }
                            length += 1
                        }
                    }
                    score = max(score, length >= 4 ? (color == side ? 100 : 90) : 2 * length + (color == side ? 1 : 0))
                }
            }
            return score
        }
    }

    mutating func simple(_ game: GoGame) -> GoMove? {
        guard let side = game.turn else { return nil }
        if game.scoring { return .accept }
        if game.passed || game.moves.count >= game.stones.count { return .pass }
        let n = game.size.rawValue
        if game.moves.isEmpty { return .place((n / 2) * n + n / 2) }
        // Extend a group toward contact. Skip surrounded points and retry
        // the next candidate after illegal suicide or superko.
        var choices = [(point: Int, value: Int)]()
        for p in game.stones.indices where game.stones[p] == nil {
            var friends = 0, enemies = 0, open = 0
            for q in [p - n, p + n, p - 1, p + 1] where game.stones.indices.contains(q) {
                if abs(p % n - q % n) > 1 { continue }
                if game.stones[q] == side { friends += 1 }
                else if game.stones[q] == nil { open += 1 }
                else { enemies += 1 }
            }
            if friends + enemies == 0 || enemies + open == 0 { continue }
            let value = (friends > 0 ? 4 : 0) + (enemies > 0 ? 3 : 0) + min(2, open)
            choices.append((p, value))
        }
        while let choice = best(choices, by: { $0.value }) {
            if game.canPlace(choice.point) { return .place(choice.point) }
            choices.removeAll { $0.point == choice.point }
        }
        return .pass
    }

    mutating func simple(_ game: StarGame) -> StarMove? {
        guard let seat = game.turn else { return nil }
        let home = game.homeCamp(for: seat)
        let goals = StarPoint.all.filter { StarGame.camp(at: $0) == game.targetCamp(for: seat) && game.piece(at: $0) != seat }
        func distance(_ p: StarPoint) -> Int {
            goals.map { max(abs(p.r - $0.r), abs(p.q - $0.q), abs(p.q + p.r - $0.q - $0.r)) }.min() ?? 0
        }
        // Consider one step or one jump and aim for an unfilled goal hole.
        var moves = [StarMove]()
        for p in StarPoint.all where game.piece(at: p) == seat {
            for q in game.legalDestinations(after: [p]) { moves.append(StarMove(path: [p, q])) }
        }
        return best(moves) { move in
            let p = move.path[0], q = move.path[1]
            return 10 * (distance(p) - distance(q)) + p.rotated(by: -home).r - q.rotated(by: -home).r
        }
    }

    mutating func simple(_ view: JunqiView) -> JunqiMove? {
        guard let seat = view.turn, view.viewer == seat, !view.deploying else { return nil }
        let board = view.board
        let goals = board.points.filter { p in
            guard let owner = view.pieces[p]?.owner, owner % 2 != seat % 2 else { return false }
            return view.pieces[p]?.rank == .flag || board.headquarters.contains(p)
        }
        func distance(_ p: Int) -> Int {
            let n = board.columns
            return goals.map { abs(p / n - $0 / n) + abs(p % n - $0 % n) }.min() ?? 0
        }
        var choices = [(JunqiMove, Int)]()
        for p in board.points {
            if view.canFlip(p) { choices.append((.flip(p), 25)) }
            guard view.pieces[p]?.owner == seat else { continue }
            for q in view.targets(from: p) {
                let priority = view.pieces[q]?.rank == .flag ? 100 : view.pieces[q] != nil ? 50 : 0
                choices.append((.move(from: p, to: q), priority + distance(p) - distance(q)))
            }
        }
        return best(choices, by: { $0.1 })?.0
    }
}
