import BoardKit
import ChessCore
import Foundation
import GoCore
import GomokuCore
import XiangqiCore

extension ExternalReport {
    /// Summarize saved runs offline. No engine, model or benchmark subprocess is needed.
    static func csv(_ directories: [String]) throws -> String {
        guard !directories.isEmpty else { throw Failure("Supply at least one run folder") }
        var rows = ["game,engine,binarySHA256,networkSHA256,nodes,visits,skill,skip,pairs,level,wins,draws,losses,"
                    + "scorePct,lower95Pct,upper95Pct,firstPct,secondPct,meanGoMargin,nativeP95ms,engineP95ms,nnRandomize"]
        for directory in directories {
            let root = URL(fileURLWithPath: directory, isDirectory: true)
            let data = try Data(contentsOf: root.appendingPathComponent("scores.json"))
            let report = try JSONDecoder().decode(Self.self, from: data)
            let log = try Data(contentsOf: root.appendingPathComponent("replays.jsonl"), options: .mappedIfSafe)
            rows += try report.checkedRows(log)
        }
        return rows.joined(separator: "\n")
    }

    private func checkedRows(_ log: Data) throws -> [String] {
        guard engine.supports(game), (1...5000).contains(pairs), !scores.isEmpty,
              Set(scores.map(\.level)).count == scores.count else { throw Failure("Invalid report") }
        var lines = log.split(separator: 10).makeIterator()
        var seeds: [Int] = []
        func check<Game: Codable & Equatable, Side: Equatable, Move: Equatable>(
            _ score: ExternalScore, opening: (inout Generator) throws -> Opening<Game>,
            moves: (Game) -> [Move], turn: (Game) -> Side?, winner: (Game) -> Side?, first: Side,
            margin: ((Game) -> Double)? = nil
        ) throws -> Double? {
            let decoder = JSONDecoder()
            var results: [Pair] = []
            var total = 0.0
            for index in 0..<pairs {
                func read(_ seat: Int) throws -> Result {
                    guard let line = lines.next() else { throw Failure("Incomplete replay log") }
                    let replay = try decoder.decode(ExternalReplay<Game>.self, from: line)
                    if seeds.count == index && seat == 0 && replay.seed > (seeds.last ?? 0) { seeds.append(replay.seed) }
                    guard seeds.indices.contains(index), seeds[index] == replay.seed, replay.game == game,
                          replay.level == score.level, replay.nativeSeat == seat else { throw Failure("Mismatched pair") }
                    var generator = Generator(seed: UInt64(replay.seed))
                    let end = replay.final
                    guard try opening(&generator).position == replay.initial, turn(end) == nil,
                          moves(end).starts(with: moves(replay.initial)) else { throw Failure("Mismatched game history") }
                    let outcome: Result = winner(end).map { ($0 == first) == (seat == 0) ? .win : .loss } ?? .draw
                    guard outcome == replay.result else { throw Failure("Mismatched replay outcome") }
                    if let margin { total += seat == 0 ? margin(end) : -margin(end) }
                    return outcome
                }
                let a = try read(0), b = try read(1)
                results.append(Pair(seed: seeds[index], higherFirst: a, higherSecond: b))
            }
            let verified = ExternalScore(level: score.level, pairs: results, native: [], engine: [])
            guard score.wins == verified.wins, score.losses == verified.losses, score.draws == verified.draws,
                  score.score == verified.score, score.firstScore == verified.firstScore,
                  score.secondScore == verified.secondScore, score.lower95 == verified.lower95,
                  score.upper95 == verified.upper95 else { throw Failure("Scores do not match replays") }
            return margin == nil ? nil : total / Double(pairs * 2)
        }

        let prefix = [game.rawValue, engine.rawValue, binarySHA256, networkSHA256 ?? "", nodes.map(String.init) ?? "",
                      visits.map(String.init) ?? "", skill.map { String($0) } ?? "", String(skip), String(pairs)]
        let rows = try scores.map { score in
            var margin: Double?
            switch game {
            case .chess:
                _ = try check(score, opening: { try $0.chess() }, moves: \.moves, turn: \.turn, winner: \.winner, first: .white)
            case .xiangqi:
                _ = try check(score, opening: { try $0.xiangqi() }, moves: \.moves, turn: \.turn, winner: \.winner, first: .red)
            case .gomoku:
                _ = try check(score, opening: { try $0.gomoku() }, moves: \.moves, turn: \.turn, winner: \.winner, first: .black)
            case .go9, .go13, .go19:
                margin = try check(score, opening: { try $0.go(game.goSize) }, moves: \.moves, turn: \.turn,
                                   winner: \.winner, first: .black) { state in
                    let score = state.score
                    return Double(score.black) - score.white
                }
            default: throw Failure("Unsupported external game")
            }
            let counts = [score.level.rawValue, String(score.wins), String(score.draws), String(score.losses)]
            let percentages = [score.score, score.lower95, score.upper95, score.firstScore, score.secondScore]
                .map { String(format: "%.3f", 100 * $0) }
            let details = [margin.map { String($0) } ?? "", String(score.nativeP95ms), String(score.engineP95ms),
                           nnRandomize.map { String($0) } ?? ""]
            return (prefix + counts + percentages + details).joined(separator: ",")
        }
        guard lines.next() == nil else { throw Failure("Extra replays after last pair") }
        return rows
    }
}
