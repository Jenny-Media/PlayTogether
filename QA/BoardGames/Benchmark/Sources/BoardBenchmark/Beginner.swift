import BoardKit
import ChessCore
import Foundation
import GoCore
import GomokuCore
import JunqiCore
import StarCore
import XiangqiCore

enum Probe: String, CaseIterable, Codable {
    case simple, mixed, easy
}

struct BeginnerGame: Codable, Equatable {
    let game: Mode
    let seed, seat: Int
    let probe: Probe
    let opponent: BoardDifficulty
    let result: Result
    let decisions, simpleDecisions: Int
}

/// One simulated learner rotates through every seat. Everyone else, including
/// a Junqi partner, plays at the selected level. Score from the learner's side.
struct BeginnerTrial {
    static let help = """
    BoardBenchmark beginner [--games chess,xiangqi,gomoku,go9,star2,flip | all]
                            [--pairs 128] [--skip 0] [--from-start] [--output NEW_FOLDER]
    Each distinct setup is played from every seat against Easy and Medium.
    --from-start uses normal starts and varies learner seeds. It omits the deterministic Easy control.
    Scores describe scripted play. Measuring human win rates requires playtesting.
    """

    let options: Options
    let fromStart: Bool
    private var probes: [Probe] { fromStart ? [.simple, .mixed] : Probe.allCases }

    init(_ arguments: [String]) throws {
        fromStart = arguments.contains("--from-start")
        let args = arguments.filter { $0 != "--from-start" }
        guard !args.contains(where: { $0.hasPrefix("--") && !["--games", "--pairs", "--skip", "--output"].contains($0) })
        else { throw Failure("Unsupported beginner option") }
        options = try Options(args)
    }

    func run() throws {
        if options.games.contains(.xiangqi) { try NativeXiangqiModel.require() }
        if options.games.contains(where: { $0.isGo }) { try NativeGoModel.require() }
        if let folder = options.output {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }
        for game in options.games {
            let games = try play(game)
            if let folder = options.output {
                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                try encoder.encode(games).write(to: folder.appendingPathComponent(game.rawValue + ".json"),
                                                options: .withoutOverwriting)
            }
            for probe in probes {
                for opponent in [BoardDifficulty.easy, .medium] {
                    let rows = games.filter { $0.probe == probe && $0.opponent == opponent }
                    let scores = Dictionary(grouping: rows, by: \.seed).sorted { $0.key < $1.key }.map { _, seats in
                        seats.map(\.result.points).reduce(0, +) / Double(seats.count)
                    }
                    let (low, high) = Stats.interval(scores)
                    let score = scores.reduce(0, +) / Double(scores.count)
                    let record = [Result.win, .draw, .loss].map { result in String(rows.count { $0.result == result }) }
                    print("\(game.rawValue) \(probe.rawValue) vs \(opponent.rawValue)  \(record.joined(separator: "/"))  "
                        + String(format: "%.1f%% [%.1f, %.1f]", score * 100, low * 100, high * 100))
                }
            }
        }
    }

    func play(_ game: Mode) throws -> [BeginnerGame] {
        func exercise<Game: Codable & Equatable, Side, Move>(
            seats: Int = 2, start: (() -> Game)? = nil, opening: (inout Generator) throws -> Opening<Game>,
            turn: (Game) -> Side?, seat: (Side) -> Int, winner: (Game) -> Side?,
            team: (Int) -> Int = { $0 },
            simple: (inout Generator, Game, Side) -> Move?,
            ai: (Game, BoardDifficulty) -> Move?, play: (inout Game, Move, Side) -> Bool
        ) throws -> [BeginnerGame] {
            var records = [BeginnerGame]()
            let starts: [(Int, Game)]
            if fromStart, let start {
                starts = (1...options.pairs).map { (options.skip + $0, start()) }
            } else {
                // Junqi starts already use fresh deals and no preset moves.
                starts = try game.openings(pairs: options.pairs, skip: options.skip, opening: opening)
            }
            for (seed, initial) in starts {
                for learner in 0..<seats {
                    for probe in probes {
                        for level in [BoardDifficulty.easy, .medium] {
                            // Keep tie breaks independent of the mixed player's
                            // decision schedule. Reuse both streams across levels.
                            let key = UInt64(seed * 8 + learner)
                            var schedule = Generator(seed: key)
                            var rng = Generator(seed: key ^ 0xd1b54a32d192ed03)
                            var decisions = 0, basic = 0
                            let context = "\(game.rawValue) \(seed) \(probe) seat \(learner) vs \(level)"
                            let end = try playGame(initial, context: context, turn: turn, play: play) { state, side in
                                guard seat(side) == learner else { return ai(state, level) }
                                decisions += 1
                                if probe == .simple || (probe == .mixed && schedule.next() % 5 == 0) {
                                    basic += 1
                                    return simple(&rng, state, side)
                                }
                                return ai(state, .easy)
                            }
                            let result: Result = winner(end).map {
                                team(seat($0)) == team(learner) ? .win : .loss
                            } ?? .draw
                            records.append(BeginnerGame(game: game, seed: seed, seat: learner, probe: probe,
                                                        opponent: level, result: result, decisions: decisions,
                                                        simpleDecisions: basic))
                        }
                    }
                }
            }
            return records
        }

        switch game {
        case .chess:
            return try exercise(start: { ChessGame() }, opening: { try $0.chess() }, turn: \.turn, seat: { $0 == .white ? 0 : 1 },
                                winner: \.winner, simple: { rng, state, _ in rng.simple(state) },
                                ai: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .xiangqi:
            return try exercise(start: { XiangqiGame() }, opening: { try $0.xiangqi() }, turn: \.turn, seat: { $0 == .red ? 0 : 1 },
                                winner: \.winner, simple: { rng, state, _ in rng.simple(state) },
                                ai: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .gomoku:
            return try exercise(start: { GomokuGame() }, opening: { try $0.gomoku() }, turn: \.turn, seat: { $0 == .black ? 0 : 1 },
                                winner: \.winner, simple: { rng, state, _ in rng.simple(state) },
                                ai: { $0.computerMove(difficulty: $1) }, play: { $0.place($1, by: $2) })
        case .go9, .go13, .go19:
            return try exercise(start: { GoGame(size: game.goSize) }, opening: { try $0.go(game.goSize) }, turn: \.turn, seat: { $0 == .black ? 0 : 1 },
                                winner: \.winner, simple: { rng, state, _ in rng.simple(state) },
                                ai: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .star2, .star3, .star4, .star6:
            let count = game == .star2 ? 2 : game == .star3 ? 3 : game == .star4 ? 4 : 6
            guard let start = StarGame(seatCount: count) else { throw Failure("Unsupported seat count") }
            return try exercise(seats: count, start: { start }, opening: { try $0.star(count) }, turn: \.turn, seat: { $0 },
                                winner: \.winner, simple: { rng, state, _ in rng.simple(state) },
                                ai: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        case .flip, .hidden, .open, .teamOpen, .teamHidden:
            guard let variant = JunqiVariant(rawValue: game.rawValue) else { throw Failure("Unknown variant") }
            return try exercise(seats: variant.seatCount, opening: { try $0.junqi(variant) },
                                turn: \.turn, seat: { $0 }, winner: {
                if case .win(let seat) = $0.result { return seat }
                return nil
            }, team: { $0 % 2 }, simple: { $0.simple($1.view(for: $2)) },
                                ai: { $0.computerMove(difficulty: $1) }, play: { $0.play($1, by: $2) })
        }
    }
}
