import BoardKit
import Foundation
import FrozenGomokuCore
import FrozenJunqiCore
import FrozenStarCore
import GomokuCore
import JunqiCore
import StarCore

// Share the benchmark's opening generator, paired scores and bootstrap.
// Only the three games with a frozen counterpart are linked into this tool.
enum Mode: String, Codable {
    case gomoku, star2, star3, star4, star6, hidden, open, teamHidden, teamOpen, flip
    var isGo: Bool { false }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

func convert<A: Encodable, B: Decodable>(_ value: A) throws -> B {
    try JSONDecoder().decode(B.self, from: JSONEncoder().encode(value))
}

struct Comparison {
    let game: Mode
    let pairs, skip: Int
    let levels: [Matchup]

    init(_ args: [String]) throws {
        let supported: [Matchup] = [.medium, .hard, .expert]
        guard (3...4).contains(args.count), let game = Mode(rawValue: args[0]),
              let pairs = Int(args[1]), (1...5000).contains(pairs),
              let skip = Int(args[2]), (0...45000).contains(skip) else {
            throw Failure("Usage: peers MODE PAIRS SKIP [medium|hard|expert]")
        }
        self.game = game
        self.pairs = pairs
        self.skip = skip
        if args.count == 4 {
            guard let level = Matchup(rawValue: args[3]), supported.contains(level) else {
                throw Failure("Expected medium, hard or expert")
            }
            levels = [level]
        } else {
            levels = supported
        }
    }

    func run() throws -> [Stats] {
        switch game {
        case .gomoku:
            return try compare(opening: { try $0.gomoku() },
                turn: { $0.turn.map { $0 == .black ? 0 : 1 } },
                winner: { $0.winner.map { $0 == .black ? 0 : 1 } },
                move: { $0.computerMove(difficulty: $1) }, play: { $0.place($1, by: $2 == 0 ? .black : .white) },
                frozenTurn: { (g: FrozenGomokuCore.GomokuGame) in g.turn.map { $0 == .black ? 0 : 1 } },
                frozenMove: { $0.computerMove(difficulty: $1) },
                frozenPlay: { $0.place($1, by: $2 == 0 ? .black : .white) })
        case .star2, .star3, .star4, .star6:
            let seats = game == .star2 ? 2 : game == .star3 ? 3 : game == .star4 ? 4 : 6
            return try compare(seats: seats, opening: { try $0.star(seats) },
                turn: \.turn, winner: \.winner,
                move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) },
                frozenTurn: { (g: FrozenStarCore.StarGame) in g.turn },
                frozenMove: { $0.computerMove(difficulty: $1) }, frozenPlay: { $0.play($1, by: $2) })
        default:
            guard let variant = JunqiCore.JunqiVariant(rawValue: game.rawValue) else {
                throw Failure("Expected a Junqi variant")
            }
            return try compare(opening: { try $0.junqi(variant) },
                turn: \.turn, winner: {
                    if case .win(let seat) = $0.result { return seat }
                    return nil
                },
                move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) },
                frozenTurn: { (g: FrozenJunqiCore.JunqiGame) in g.turn },
                frozenMove: { $0.computerMove(difficulty: $1) }, frozenPlay: { $0.play($1, by: $2) })
        }
    }

    private func compare<Game: Codable & Equatable, Frozen: Codable, Move: Codable, OldMove: Codable>(
        seats: Int = 2, opening: (inout Generator) throws -> Opening<Game>,
        turn: (Game) -> Int?, winner: (Game) -> Int?,
        move: (Game, BoardDifficulty) -> Move?, play: (inout Game, Move, Int) -> Bool,
        frozenTurn: (Frozen) -> Int?, frozenMove: (Frozen, BoardDifficulty) -> OldMove?,
        frozenPlay: (inout Frozen, OldMove, Int) -> Bool
    ) throws -> [Stats] {
        let starts = try game.openings(pairs: pairs, skip: skip, opening: opening)
        return try levels.map { level in
            var results = [Pair]()
            for (index, entry) in starts.enumerated() {
                let (seed, initial) = entry
                let challenger = 1 + (skip + index) % (seats - 1)
                func round(candidate: Int, opponent: Int) throws -> Result {
                    let context = "\(game.rawValue) \(level.rawValue) seed \(seed) candidate \(candidate)"
                    var current = initial
                    var frozen: Frozen = try convert(initial)
                    var count = 0
                    while let seat = turn(current) {
                        guard count < 2000, frozenTurn(frozen) == seat else {
                            throw Failure("Turn mismatch or decision limit in \(context)")
                        }
                        // Junqi partners share a policy. Additional Star seats play frozen Medium.
                        let side = seat % seats
                        let decision: Move?
                        if side == candidate {
                            decision = move(current, level.higher)
                        } else {
                            let choice = frozenMove(frozen, side == opponent ? level.higher : .medium)
                            decision = try choice.map { try convert($0) }
                        }
                        guard let decision, play(&current, decision, seat),
                              try frozenPlay(&frozen, convert(decision), seat) else {
                            throw Failure("Missing or rejected move \(count + 1) in \(context)")
                        }
                        count += 1
                    }
                    guard count > 0, frozenTurn(frozen) == nil,
                          try convert(current) as Game == current,
                          try convert(frozen) as Game == current else {
                        throw Failure("Final save mismatch in \(context)")
                    }
                    guard let victor = winner(current) else { return .draw }
                    let side = victor % seats
                    return side == candidate ? .win : side == opponent ? .loss : .other
                }
                results.append(try Pair(seed: seed, higherFirst: round(candidate: 0, opponent: challenger),
                                        higherSecond: round(candidate: challenger, opponent: 0)))
            }
            return Stats(game: game, matchup: level, pairs: results, times: [:])
        }
    }
}

do {
    let rows = try Comparison(Array(CommandLine.arguments.dropFirst())).run()
    print("game,level,pairs,wins,draws,losses,otherWins,scorePct,lo95Pct,hi95Pct,firstPct,secondPct")
    for row in rows {
        let record = [row.game.rawValue, row.matchup.rawValue, String(row.pairs.count),
                      String(row.wins), String(row.draws), String(row.losses), String(row.otherWins)]
        let percentages = [row.score, row.lower95, row.upper95, row.firstScore, row.secondScore]
        print((record + percentages.map { String(format: "%.3f", $0 * 100) }).joined(separator: ","))
    }
} catch {
    FileHandle.standardError.write(Data("Peer comparison failed: \(error)\n".utf8))
    exit(1)
}
