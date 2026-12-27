import BoardKit
import ChessCore
import Foundation
import GoCore
import GomokuCore
import JunqiCore
import StarCore
import XiangqiCore

enum Mode: String, CaseIterable, Codable {
    case chess, xiangqi, gomoku, go9, go13, go19, star2, star3, star4, star6
    case flip, hidden, open, teamHidden, teamOpen

    var supportsExpert: Bool { self == .chess || self == .xiangqi }
    var isGo: Bool { self == .go9 || self == .go13 || self == .go19 }

    static let standard: [Self] = [.chess, .xiangqi, .gomoku, .go9, .star2, .flip]

    func run(_ options: Options, log: FileHandle? = nil) throws -> [Stats] {
        let tournament = Tournament(game: self, options: options, log: log)
        switch self {
        case .chess:
            return try tournament.run(opening: { try $0.chess() }, turn: \.turn,
                                      seat: { $0 == .white ? 0 : 1 }, winner: \.winner,
                                      move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .xiangqi:
            return try tournament.run(opening: { try $0.xiangqi() }, turn: \.turn,
                                      seat: { $0 == .red ? 0 : 1 }, winner: \.winner,
                                      move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .gomoku:
            return try tournament.run(opening: { try $0.gomoku() }, turn: \.turn,
                                      seat: { $0 == .black ? 0 : 1 }, winner: \.winner,
                                      move: { $0.computerMove(difficulty: $1) }, play: { $0.place($1, by: $2) })
        case .go9, .go13, .go19:
            let size: GoSize = self == .go9 ? .nine : self == .go13 ? .thirteen : .nineteen
            return try tournament.run(opening: { try $0.go(size) }, turn: \.turn,
                                      seat: { $0 == .black ? 0 : 1 }, winner: \.winner,
                                      move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .star2, .star3, .star4, .star6:
            let seats = self == .star2 ? 2 : self == .star3 ? 3 : self == .star4 ? 4 : 6
            return try tournament.run(seats: seats, opening: { try $0.star(seats) }, turn: \.turn,
                                      seat: { $0 }, winner: \.winner,
                                      move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .flip, .hidden, .open, .teamHidden, .teamOpen:
            guard let variant = JunqiVariant(rawValue: rawValue) else { throw Failure("Unknown Junqi variant") }
            return try tournament.run(opening: { try $0.junqi(variant) }, turn: \.turn,
                                      seat: { $0 % 2 }, winner: { game in
                if case .win(let seat) = game.result { return seat }
                return nil
            }, move: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        }
    }
}

struct Replay<Game: Encodable>: Encodable {
    let game: Mode
    let seed: Int
    let matchup: Matchup
    let higherSeat, lowerSeat: Int
    let result: Result
    let initial, final: Game
}

struct Tournament {
    let game: Mode
    let options: Options
    let log: FileHandle?

    func run<Game: Codable & Equatable, Side, Move>(
        seats: Int = 2,
        opening: (inout Generator) throws -> Opening<Game>,
        turn: (Game) -> Side?, seat: (Side) -> Int, winner: (Game) -> Side?,
        move: (Game, BoardDifficulty) -> Move?, play: (inout Game, Move, Side) -> Bool
    ) throws -> [Stats] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var seen = Set<Data>()
        var seed = 0
        var starts: [(Int, Game)] = []
        // Skip *distinct positions*, not seeds. A different move order can reach the same board.
        while starts.count < options.pairs {
            seed += 1
            guard seed <= 50_000 else { throw Failure("Insufficient distinct openings for \(game.rawValue)") }
            var rng = Generator(seed: UInt64(seed))
            let start = try opening(&rng)
            guard seen.insert(start.key).inserted, seen.count > options.skip else { continue }
            starts.append((seed, start.position))
        }

        return try options.matchups.filter { $0 != .expert || game.supportsExpert }.map { matchup in
            var times: [BoardDifficulty: [UInt64]] = [:]
            var pairs: [Pair] = []
            for (index, entry) in starts.enumerated() {
                let (seed, initial) = entry
                // In a multi-seat race, rotate the challenger. Other seats stay at Medium.
                let challenger = 1 + (index + options.skip) % (seats - 1)
                func gameResult(higher: Int, lower: Int) throws -> Result {
                    let context = "\(game.rawValue) seed \(seed), \(matchup.rawValue) seat \(higher)"
                    var state = initial
                    var count = 0
                    while let side = turn(state) {
                        guard count < 2000 else { throw Failure("Decision limit reached in \(context)") }
                        let player = seat(side)
                        let level = player == higher ? matchup.higher : player == lower ? matchup.lower : .medium
                        let start = DispatchTime.now().uptimeNanoseconds
                        let choice = move(state, level)
                        let elapsed = DispatchTime.now().uptimeNanoseconds - start
                        guard let choice, play(&state, choice, side) else {
                            throw Failure("Illegal or missing decision \(count + 1) in \(context)")
                        }
                        times[level, default: []].append(elapsed)
                        count += 1
                    }
                    let saved = try encoder.encode(state)
                    guard count > 0, try JSONDecoder().decode(Game.self, from: saved) == state else {
                        throw Failure("Replay mismatch in \(context)")
                    }
                    let result: Result
                    if let won = winner(state).map(seat) {
                        result = won == higher ? .win : won == lower ? .loss : .other
                    } else {
                        result = .draw
                    }
                    if let log {
                        let replay = Replay(game: game, seed: seed, matchup: matchup, higherSeat: higher,
                                            lowerSeat: lower, result: result, initial: initial, final: state)
                        var data = try encoder.encode(replay)
                        data.append(0x0A)
                        try log.write(contentsOf: data)
                    }
                    return result
                }
                pairs.append(try Pair(seed: seed, higherFirst: gameResult(higher: 0, lower: challenger),
                                      higherSecond: gameResult(higher: challenger, lower: 0)))
            }
            return Stats(game: game, matchup: matchup, pairs: pairs, times: times)
        }
    }
}
