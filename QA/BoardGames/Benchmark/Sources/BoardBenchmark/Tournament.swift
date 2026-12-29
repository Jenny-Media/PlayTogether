import BoardKit
import ChessCore
import Foundation
import GoCore
import GomokuCore
import JunqiCore
import StarCore
import XiangqiCore

/// Check the CLI's native resource before creating output or starting a
/// reference engine. SwiftPM's Bundle.module traps if the bundle is absent.
enum NativeGoModel {
    static func require(in directory: URL = Bundle.main.bundleURL) throws {
        let resource = directory.appendingPathComponent("GoCore_GoCore.bundle")
        guard let file = Bundle(url: resource)?.url(forResource: "g170e-b10c128", withExtension: "bin"),
              try ExternalOptions.checksum(file) == "49b75eacdfd8587fe153e6889070d509504750a45fda16105e67bf8c456148d4",
              GoGame.hasUltimateEvaluator else {
            throw Failure("Missing or invalid native Go model. Rebuild BoardBenchmark with its GoCore resource bundle.")
        }
    }
}

enum NativeXiangqiModel {
    static func require() throws {
        guard XiangqiGame.hasUltimateEvaluator else {
            throw Failure("Missing or invalid XiangqiCore_XiangqiCore.bundle. Rebuild BoardBenchmark with its resource bundle.")
        }
    }
}

enum Mode: String, CaseIterable, Codable {
    case chess, xiangqi, gomoku, go9, go13, go19, star2, star3, star4, star6
    case flip, hidden, open, teamHidden, teamOpen

    var isGo: Bool { self == .go9 || self == .go13 || self == .go19 }

    var goSize: GoSize { self == .go9 ? .nine : self == .go13 ? .thirteen : .nineteen }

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
            let size = goSize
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
        let starts = try game.openings(pairs: options.pairs, skip: options.skip, opening: opening)
        return try options.matchups.map { matchup in
            var times: [BoardDifficulty: [UInt64]] = [:]
            var pairs: [Pair] = []
            for (index, entry) in starts.enumerated() {
                let (seed, initial) = entry
                // In a multi-seat race, rotate the challenger. Other seats stay at Medium.
                let challenger = 1 + (index + options.skip) % (seats - 1)
                func gameResult(higher: Int, lower: Int) throws -> Result {
                    let context = "\(game.rawValue) seed \(seed), \(matchup.rawValue) seat \(higher)"
                    let state = try playGame(initial, context: context, turn: turn, play: play) { state, side in
                        let player = seat(side)
                        let level = player == higher ? matchup.higher : player == lower ? matchup.lower : .medium
                        let start = DispatchTime.now().uptimeNanoseconds
                        let choice = move(state, level)
                        times[level, default: []].append(DispatchTime.now().uptimeNanoseconds - start)
                        return choice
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

let benchmarkDecisionLimit = 2_000

/// The same app rules, move cap and save validation apply to every opponent.
func playGame<Game: Codable & Equatable, Side, Move>(
    _ initial: Game, context: String, turn: (Game) -> Side?,
    play: (inout Game, Move, Side) -> Bool,
    choose: (Game, Side) throws -> Move?
) throws -> Game {
    var state = initial
    var count = 0
    while let side = turn(state) {
        guard count < benchmarkDecisionLimit else { throw Failure("Decision limit reached in \(context)") }
        guard let choice = try choose(state, side), play(&state, choice, side) else {
            throw Failure("Illegal or missing decision \(count + 1) in \(context)")
        }
        count += 1
    }
    let data = try JSONEncoder().encode(state)
    guard count > 0, try JSONDecoder().decode(Game.self, from: data) == state else {
        throw Failure("Replay mismatch in \(context)")
    }
    return state
}
