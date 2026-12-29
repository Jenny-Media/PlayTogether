import BoardKit
import ChessCore
import Foundation
import GoCore
import GomokuCore
import XiangqiCore

struct ExternalScore: Codable {
    let level: BoardDifficulty
    let wins, draws, losses: Int
    let score, lower95, upper95, firstScore, secondScore: Double
    let nativeP95ms, engineP95ms: Double

    init(level: BoardDifficulty, pairs: [Pair], native: [UInt64], engine: [UInt64]) {
        self.level = level
        let results = pairs.flatMap { [$0.higherFirst, $0.higherSecond] }
        wins = results.filter { $0 == .win }.count
        draws = results.filter { $0 == .draw }.count
        losses = results.filter { $0 == .loss }.count
        firstScore = pairs.map(\.higherFirst.points).reduce(0, +) / Double(pairs.count)
        secondScore = pairs.map(\.higherSecond.points).reduce(0, +) / Double(pairs.count)
        score = (Double(wins) + Double(draws) * 0.5) / Double(results.count)
        (lower95, upper95) = Stats.interval(pairs.map(\.score))
        nativeP95ms = Stats.p95(native)
        engineP95ms = Stats.p95(engine)
    }

    var line: String {
        "\(level.rawValue) \(wins)/\(draws)/\(losses) " +
            String(format: "%.1f%% [%.1f, %.1f] by seat %.1f/%.1f p95 %.2f/%.2f ms",
                   score * 100, lower95 * 100, upper95 * 100, firstScore * 100, secondScore * 100,
                   nativeP95ms, engineP95ms)
    }
}

struct ExternalReport: Codable {
    let game: Mode
    let engine: ReferenceEngine
    let name, binarySHA256: String
    let networkSHA256: String?
    let threads, pairs, skip: Int
    let nodes, visits: Int?
    let skill: Double?
    let nnRandomize: Bool?
    let scores: [ExternalScore]
    // Both are absent in historical archives. Never pool those runs.
    let nativeSHA256, replaySHA256: String?
}

struct ExternalReplay<Game: Codable>: Codable {
    let game: Mode
    let seed: Int
    let level: BoardDifficulty
    let nativeSeat: Int
    let result: Result
    let initial, final: Game
}

extension ExternalOptions {
    func run() throws {
        if game == .xiangqi, levels.contains(where: { $0 != .easy }) { try NativeXiangqiModel.require() }
        if game.isGo && levels.contains(where: { $0 != .easy }) { try NativeGoModel.require() }
        let networkHash = try verifiedNetwork()
        let binaryHash = try Self.checksum(binary)
        guard let executable = Bundle.main.executableURL else { throw Failure("Missing native executable") }
        let nativeHash = try Self.checksum(executable)
        var log: FileHandle?
        if let output {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
            let file = output.appendingPathComponent("replays.jsonl")
            try Data().write(to: file, options: .withoutOverwriting)
            log = try FileHandle(forWritingTo: file)
        }
        let player = try ReferencePlayer(self)
        print("\(game.rawValue), \(pairs) pairs per level against \(player.name). Native W/D/L, score [95%], p95 native/engine.")
        let scores: [ExternalScore]
        switch game {
        case .chess:
            scores = try compete(player, log, opening: { try $0.chess() }, turn: \.turn, first: ChessSide.white,
                                 winner: \.winner, native: { $0.computerMove(difficulty: $1) },
                                 external: { try player.choose(history: $0.moves, legal: $0.legalMoves) },
                                 play: { $0.play($1, by: $2) })
        case .xiangqi:
            scores = try compete(player, log, opening: { try $0.xiangqi() }, turn: \.turn, first: XiangqiSide.red,
                                 winner: \.winner, native: { $0.computerMove(difficulty: $1) },
                                 external: { try player.choose(history: $0.moves, legal: $0.legalMoves) },
                                 play: { $0.play($1, by: $2) })
        case .gomoku:
            scores = try compete(player, log, opening: { try $0.gomoku() }, turn: \.turn, first: GomokuStone.black,
                                 winner: \.winner, native: { $0.computerMove(difficulty: $1) },
                                 external: player.choose, play: { $0.place($1, by: $2) })
        case .go9, .go13, .go19:
            scores = try compete(player, log, opening: { try $0.go(game.goSize) }, turn: \.turn, first: GoSide.black,
                                 winner: \.winner, native: { $0.computerMove(difficulty: $1) },
                                 external: player.choose, play: { $0.play($1, by: $2) })
        default: throw Failure("No external engine for \(game.rawValue)")
        }
        try player.finish()
        try log?.close()
        if let output {
            guard try Self.checksum(executable) == nativeHash else {
                throw Failure("Native executable changed during the run")
            }
            let replayHash = try Self.checksum(output.appendingPathComponent("replays.jsonl"))
            let report = ExternalReport(game: game, engine: engine, name: player.name, binarySHA256: binaryHash,
                                        networkSHA256: networkHash, threads: 1, pairs: pairs, skip: skip,
                                        nodes: game.isGo ? nil : budget, visits: game.isGo ? budget : nil,
                                        skill: skill, nnRandomize: game.isGo ? false : nil, scores: scores,
                                        nativeSHA256: nativeHash, replaySHA256: replayHash)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
            try encoder.encode(report).write(to: output.appendingPathComponent("scores.json"), options: .withoutOverwriting)
        }
    }

    private func compete<Game: Codable & Equatable, Side: Equatable, Move>(
        _ player: ReferencePlayer, _ log: FileHandle?,
        opening: (inout Generator) throws -> Opening<Game>, turn: (Game) -> Side?, first: Side,
        winner: (Game) -> Side?, native: (Game, BoardDifficulty) -> Move?, external: (Game) throws -> Move,
        play: (inout Game, Move, Side) -> Bool
    ) throws -> [ExternalScore] {
        let starts = try game.openings(pairs: pairs, skip: skip, opening: opening)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try levels.map { level in
            var nativeTimes: [UInt64] = [], engineTimes: [UInt64] = []
            var results: [Pair] = []
            for (seed, initial) in starts {
                func match(_ seat: Int) throws -> Result {
                    let context = "\(game.rawValue) seed \(seed), \(level.rawValue) native seat \(seat)"
                    func isNative(_ side: Side) -> Bool { (side == first) == (seat == 0) }
                    try player.newGame()
                    let end = try playGame(initial, context: context, turn: turn, play: play) { state, side in
                        let start = DispatchTime.now().uptimeNanoseconds
                        if isNative(side) {
                            let move = native(state, level)
                            nativeTimes.append(DispatchTime.now().uptimeNanoseconds - start)
                            return move
                        }
                        do {
                            let move = try external(state)
                            engineTimes.append(DispatchTime.now().uptimeNanoseconds - start)
                            return move
                        } catch { throw Failure("\(context) \(error)") }
                    }
                    let outcome: Result = winner(end).map { isNative($0) ? .win : .loss } ?? .draw
                    if let log {
                        let replay = ExternalReplay(game: game, seed: seed, level: level, nativeSeat: seat,
                                                    result: outcome, initial: initial, final: end)
                        var data = try encoder.encode(replay)
                        data.append(0x0A)
                        try log.write(contentsOf: data)
                    }
                    return outcome
                }
                // Pair stores the tracked player's results. Here that is always the Swift player.
                results.append(try Pair(seed: seed, higherFirst: match(0), higherSecond: match(1)))
            }
            let score = ExternalScore(level: level, pairs: results, native: nativeTimes, engine: engineTimes)
            print(score.line)
            return score
        }
    }
}
