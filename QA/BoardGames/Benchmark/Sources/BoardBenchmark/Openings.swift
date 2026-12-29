import BoardKit
import Foundation
import GomokuCore
import JunqiCore
import StarCore
#if !PRACTICE_PEERS
import ChessCore
import GoCore
import XiangqiCore
#endif

/// SplitMix64. Only opening generation and the bootstrap use randomness.
struct Generator: RandomNumberGenerator {
    var seed: UInt64

    mutating func next() -> UInt64 {
        seed &+= 0x9e3779b97f4a7c15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }

    mutating func pick<T>(_ choices: [T]) throws -> T {
        guard !choices.isEmpty else { throw Failure("No legal opening move") }
        return choices[Int(next() % UInt64(choices.count))]
    }
}

struct Opening<Game> {
    let position: Game
    let key: Data

    init(_ position: Game, layout: some Encodable) throws {
        self.position = position
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        key = try encoder.encode(layout)
    }
}

extension Generator {
    #if !PRACTICE_PEERS
    mutating func xiangqi() throws -> Opening<XiangqiGame> {
        var game = XiangqiGame()
        for _ in 0..<4 {
            let choices = game.legalMoves.filter { move in
                guard let piece = game.piece(at: move.from), game.piece(at: move.to) == nil else { return false }
                let advance = abs(move.from.row - move.to.row)
                switch piece.kind {
                case .cannon: return advance == 0 && (2...6).contains(move.to.column)
                case .horse: return advance == 2
                case .soldier: return (2...6).contains(move.to.column)
                case .elephant: return move.to.column == 4
                case .chariot: return advance == 0 && abs(move.to.column - move.from.column) == 1
                default: return false
                }
            }
            guard let side = game.turn, try game.play(pick(choices), by: side) else {
                throw Failure("Invalid Xiangqi opening")
            }
        }
        return try Opening(game, layout: (0..<90).map { game.piece(at: .init(row: $0 / 9, column: $0 % 9)) })
    }

    mutating func chess() throws -> Opening<ChessGame> {
        var game = ChessGame()
        for _ in 0..<6 {
            let choices = game.legalMoves.filter { move in
                guard let piece = game.piece(at: move.from), game.piece(at: move.to) == nil else { return false }
                switch piece.kind {
                case .pawn: return (1...6).contains(move.to.column) && [1, 6].contains(move.from.row)
                case .knight: return [0, 7].contains(move.from.row) && [2, 5].contains(move.to.column)
                default: return false
                }
            }
            guard let side = game.turn, try game.play(pick(choices), by: side) else {
                throw Failure("Invalid Chess opening")
            }
        }
        return try Opening(game, layout: (0..<64).map { game.piece(at: .init(row: $0 / 8, column: $0 % 8)) })
    }

    #endif

    mutating func gomoku() throws -> Opening<GomokuGame> {
        var game = GomokuGame()
        let center = GomokuGame.size / 2
        let radius = try pick([2, 3])
        let span = (center - radius)...(center + radius)
        let points = span.flatMap { row in span.map { GomokuPoint(row: row, column: $0) } }
        game.place(GomokuPoint(row: center, column: center), by: .black)
        for _ in 0..<(2 * radius - 1) {
            guard let side = game.turn, try game.place(pick(points.filter(game.canPlace)), by: side) else {
                throw Failure("Invalid Gomoku opening")
            }
        }
        let width = GomokuGame.size
        return try Opening(game, layout: (0..<(width * width)).map {
            game.stone(at: .init(row: $0 / width, column: $0 % width))
        })
    }

    #if !PRACTICE_PEERS
    mutating func go(_ size: GoSize) throws -> Opening<GoGame> {
        var game = GoGame(size: size)
        let width = size.rawValue
        for quadrant in [0, 1, 2, 3].shuffled(using: &self) {
            let lines = size == .nine ? [1, 2, 3] : [2, 3, 4]
            let y = try pick(lines), x = try pick(lines)
            let row = quadrant < 2 ? y : width - 1 - y
            let column = quadrant.isMultiple(of: 2) ? x : width - 1 - x
            guard let side = game.turn, game.play(.place(row * width + column), by: side) else {
                throw Failure("Invalid Go opening")
            }
        }
        return try Opening(game, layout: game.stones)
    }

    #endif

    mutating func star(_ count: Int) throws -> Opening<StarGame> {
        guard var game = StarGame(seatCount: count) else { throw Failure("Invalid seat count") }
        let rounds = try pick([2, 3])
        for _ in 0..<(count * rounds) {
            guard let seat = game.turn else { throw Failure("No active seat") }
            let from = try pick(StarPoint.all.filter {
                game.piece(at: $0) == seat && !game.legalDestinations(after: [$0]).isEmpty
            })
            let to = try pick(game.legalDestinations(after: [from]))
            guard game.play(StarMove(path: [from, to]), by: seat) else {
                throw Failure("Invalid Chinese Checkers opening")
            }
        }
        return try Opening(game, layout: StarPoint.all.map { game.piece(at: $0) })
    }

    mutating func junqi(_ variant: JunqiVariant) throws -> Opening<JunqiGame> {
        var game = JunqiGame(variant: variant, using: &self)
        let board = JunqiBoard(variant: variant)
        while game.deploying {
            guard let seat = game.turn, game.play(.deploy(board.deployment(for: seat, using: &self)), by: seat) else {
                throw Failure("Invalid Junqi deployment")
            }
        }
        // Only the host record sees the full deal. computerMove still uses the active player's view.
        return try Opening(game, layout: game)
    }
}

extension Mode {
    func openings<Game>(pairs: Int, skip: Int, opening: (inout Generator) throws -> Opening<Game>) throws -> [(Int, Game)] {
        var starts: [(Int, Game)] = []
        try forEachOpening(count: skip + pairs, opening: opening) { index, seed, game in
            if index >= skip { starts.append((seed, game)) }
        }
        return starts
    }

    /// The runner and offline verifier must count the same distinct layouts.
    func forEachOpening<Game>(count: Int, opening: (inout Generator) throws -> Opening<Game>,
                              visit: (Int, Int, Game) -> Void) throws {
        var seen = Set<Data>()
        var seed = 0
        // Skip *distinct positions*, not seeds. A different move order can reach the same board.
        while seen.count < count {
            seed += 1
            guard seed <= 50_000 else { throw Failure("Insufficient distinct openings for \(rawValue)") }
            var rng = Generator(seed: UInt64(seed))
            let start = try opening(&rng)
            if seen.insert(start.key).inserted { visit(seen.count - 1, seed, start.position) }
        }
    }
}
