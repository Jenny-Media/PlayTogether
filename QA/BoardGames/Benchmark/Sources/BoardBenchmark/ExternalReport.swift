import BoardKit
import ChessCore
import Foundation
import GoCore
import GomokuCore
import XiangqiCore

extension ExternalReport {
    /// Summarize saved runs offline. No engine, model or benchmark subprocess is needed.
    static func csv(_ directories: [String], allowLegacy: Bool = false) throws -> String {
        guard !directories.isEmpty else { throw Failure("Supply at least one run folder") }
        var rows = ["game,engine,binarySHA256,networkSHA256,nodes,visits,skill,skip,pairs,level,wins,draws,losses,"
                    + "scorePct,lower95Pct,upper95Pct,firstPct,secondPct,meanGoMargin,nativeP95ms,engineP95ms,nnRandomize,"
                    + "nativeSHA256,replaySHA256"]
        rows += try verify(loadRuns(directories, allowLegacy: allowLegacy))
        return rows.joined(separator: "\n")
    }

    static func validSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func loadRuns(_ directories: [String], allowLegacy: Bool) throws -> [(Self, URL)] {
        let runs = try directories.map(load)
        for (report, _) in runs {
            guard validSHA256(report.binarySHA256) else { throw Failure("Invalid engine binary SHA-256") }
            if report.nativeSHA256 == nil && report.replaySHA256 == nil {
                guard allowLegacy && runs.count == 1 else {
                    throw Failure("Missing native and replay hashes. Inspect a single legacy run with --allow-legacy.")
                }
                continue
            }
            guard let native = report.nativeSHA256, validSHA256(native),
                  report.replaySHA256 != nil else { throw Failure("Incomplete or invalid run hashes") }
        }
        return runs
    }

    // A report must describe a configuration that the runner can produce.
    // Older KataGo archives predate the fixed symmetry setting.
    private var validProfile: Bool {
        guard engine.supports(game), threads == 1, engine.accepts(skill: skill) else { return false }
        if engine == .katago {
            return nodes == nil && engine.budgetRange.contains(visits ?? 0)
                && networkSHA256 == ExternalOptions.goNetworkHash
                && (nnRandomize == false || (nativeSHA256 == nil && nnRandomize == nil))
        }
        guard visits == nil, nnRandomize == nil, engine.budgetRange.contains(nodes ?? 0) else { return false }
        guard let networkSHA256 else { return true }
        return engine == .fairy && networkSHA256 == ExternalOptions.networkHash(for: game)
    }

    private static func load(_ directory: String) throws -> (Self, URL) {
        let root = URL(fileURLWithPath: directory, isDirectory: true)
        let data = try Data(contentsOf: root.appendingPathComponent("scores.json"))
        let report = try JSONDecoder().decode(Self.self, from: data)
        guard report.engine.accepts(name: report.name) else {
            throw Failure("Engine name does not match \(report.engine.rawValue) in \(directory)")
        }
        guard report.validProfile else { throw Failure("Invalid opponent settings in \(directory)") }
        guard ExternalOptions.pairRange.contains(report.pairs),
              ExternalOptions.skipRange.contains(report.skip), !report.scores.isEmpty,
              Set(report.scores.map(\.level)).count == report.scores.count else { throw Failure("Invalid report") }
        return (report, root.appendingPathComponent("replays.jsonl"))
    }

    /// Generate the distinct opening sequence once per mode, even for many small batches.
    /// Keep only the seeds, then reconstruct each requested position for both seats.
    private static func verify(_ runs: [(Self, URL)], collect: ([Pair]) -> Void = { _ in }) throws -> [String] {
        var limits: [Mode: Int] = [:]
        for (report, _) in runs {
            limits[report.game] = max(limits[report.game, default: 0], report.skip + report.pairs)
        }
        var sequences: [Mode: [Int]] = [:]
        for (game, count) in limits {
            var seeds: [Int] = []
            func generate<Game>(_ opening: (inout Generator) throws -> Opening<Game>) throws {
                try game.forEachOpening(count: count, opening: opening) { _, seed, _ in seeds.append(seed) }
            }
            switch game {
            case .chess: try generate { try $0.chess() }
            case .xiangqi: try generate { try $0.xiangqi() }
            case .gomoku: try generate { try $0.gomoku() }
            case .go9, .go13, .go19: try generate { try $0.go(game.goSize) }
            default: throw Failure("Unsupported external game")
            }
            sequences[game] = seeds
        }
        return try runs.flatMap { report, url in
            guard let seeds = sequences[report.game] else { throw Failure("Missing opening sequence") }
            let range = report.skip..<(report.skip + report.pairs)
            let log = try Data(contentsOf: url, options: .mappedIfSafe)
            if let digest = report.replaySHA256, ExternalOptions.checksum(log) != digest {
                throw Failure("Replay SHA-256 does not match scores.json in \(url.deletingLastPathComponent().path)")
            }
            return try report.checkedRows(log, seeds: seeds[range], collect: collect)
        }
    }

    private func checkedRows(_ log: Data, seeds: ArraySlice<Int>, collect: ([Pair]) -> Void) throws -> [String] {
        var lines = log.split(separator: 10).makeIterator()
        func check<Game: Codable & Equatable, Side: Equatable, Move: Equatable>(
            _ score: ExternalScore, opening: (inout Generator) throws -> Opening<Game>,
            moves: (Game) -> [Move], turn: (Game) -> Side?, winner: (Game) -> Side?, first: Side,
            validEnd: (Game) -> Bool,
            margin: ((Game) -> Double)? = nil
        ) throws -> Double? {
            let decoder = JSONDecoder()
            var results: [Pair] = []
            var total = 0.0
            for index in seeds.indices {
                let seed = seeds[index]
                var generator = Generator(seed: UInt64(seed))
                let initial = try opening(&generator).position
                let prefix = moves(initial)
                func read(_ seat: Int) throws -> Result {
                    guard let line = lines.next() else { throw Failure("Incomplete replay log") }
                    let replay = try decoder.decode(ExternalReplay<Game>.self, from: line)
                    guard replay.seed == seed, replay.initial == initial else {
                        throw Failure("Wrong opening for \(game.rawValue) at offset \(index), expected seed \(seed)")
                    }
                    guard replay.game == game,
                          replay.level == score.level, replay.nativeSeat == seat else { throw Failure("Mismatched pair") }
                    // Game decoders already replay every legal move. Also require a
                    // continuation and ending the external runner could have produced.
                    let end = replay.final
                    let history = moves(end)
                    guard turn(end) == nil, (1...benchmarkDecisionLimit).contains(history.count - prefix.count),
                          history.starts(with: prefix), validEnd(end) else {
                        throw Failure("Invalid \(game.rawValue) game history for seed \(seed), native seat \(seat)")
                    }
                    let outcome: Result = winner(end).map { ($0 == first) == (seat == 0) ? .win : .loss } ?? .draw
                    guard outcome == replay.result else { throw Failure("Mismatched replay outcome") }
                    if let margin { total += seat == 0 ? margin(end) : -margin(end) }
                    return outcome
                }
                let a = try read(0), b = try read(1)
                results.append(Pair(seed: seed, higherFirst: a, higherSecond: b))
            }
            let verified = ExternalScore(level: score.level, pairs: results, native: [], engine: [])
            guard score.wins == verified.wins, score.losses == verified.losses, score.draws == verified.draws,
                  score.score == verified.score, score.firstScore == verified.firstScore,
                  score.secondScore == verified.secondScore, score.lower95 == verified.lower95,
                  score.upper95 == verified.upper95 else { throw Failure("Scores do not match replays") }
            collect(results)
            return margin == nil ? nil : total / Double(pairs * 2)
        }

        let prefix = [game.rawValue, engine.rawValue, binarySHA256, networkSHA256 ?? "", nodes.map(String.init) ?? "",
                      visits.map(String.init) ?? "", skill.map { String($0) } ?? "", String(skip), String(pairs)]
        let rows = try scores.map { score in
            var margin: Double?
            switch game {
            case .chess:
                _ = try check(score, opening: { try $0.chess() }, moves: \.moves, turn: \.turn,
                              winner: \.winner, first: .white, validEnd: {
                    $0.whiteSeat == 0 && $0.finish != .resignation && $0.finish != .agreedDraw
                })
            case .xiangqi:
                _ = try check(score, opening: { try $0.xiangqi() }, moves: \.moves, turn: \.turn,
                              winner: \.winner, first: .red, validEnd: {
                    $0.redSeat == 0 && $0.finish != .resignation && $0.finish != .agreedDraw
                })
            case .gomoku:
                _ = try check(score, opening: { try $0.gomoku() }, moves: \.moves, turn: \.turn,
                              winner: \.winner, first: .black, validEnd: {
                    if case .resigned = $0.outcome { return false }
                    return $0.blackSeat == 0
                })
            case .go9, .go13, .go19:
                margin = try check(score, opening: { try $0.go(game.goSize) }, moves: \.moves, turn: \.turn,
                                   winner: \.winner, first: .black, validEnd: { end in
                    guard end.size == game.goSize, end.blackSeat == 0, end.resigned == nil,
                          end.moves.suffix(4).elementsEqual([.pass, .pass, .accept, .accept]) else { return false }
                    return end.moves.dropLast(4).allSatisfy {
                        switch $0 {
                        case .place, .pass: true
                        case .mark, .resume, .accept: false
                        }
                    }
                }) { state in
                    let score = state.score
                    return Double(score.black) - score.white
                }
            default: throw Failure("Unsupported external game")
            }
            let counts = [score.level.rawValue, String(score.wins), String(score.draws), String(score.losses)]
            let percentages = [score.score, score.lower95, score.upper95, score.firstScore, score.secondScore]
                .map { String(format: "%.3f", 100 * $0) }
            let details = [margin.map { String($0) } ?? "", String(score.nativeP95ms), String(score.engineP95ms),
                           nnRandomize.map { String($0) } ?? "", nativeSHA256 ?? "legacy-unverified", replaySHA256 ?? ""]
            return (prefix + counts + percentages + details).joined(separator: ",")
        }
        guard lines.next() == nil else { throw Failure("Extra replays after last pair") }
        return rows
    }
}

/// Pool full opening pairs, never percentages or interval endpoints. Ranges
/// may be split across runs for parallel local validation.
extension ExternalReport {
    static func checkGo(_ directories: [String], allowLegacy: Bool = false) throws -> (summary: String, passed: Bool) {
        let parts = try loadRuns(directories, allowLegacy: allowLegacy).sorted { $0.0.skip < $1.0.skip }
        guard let first = parts.first?.0, first.game.isGo
        else { throw Failure("Supply runs for one Go size") }
        var count = 0
        for (report, _) in parts {
            guard report.nativeSHA256 == first.nativeSHA256 else {
                throw Failure("Cannot pool different native benchmark builds")
            }
            guard report.game == first.game, report.engine == .katago,
                  report.name == "KataGo 1.19.0+g170-b6c96-s175M",
                  report.networkSHA256 == ExternalOptions.goNetworkHash,
                  report.binarySHA256 == first.binarySHA256, report.nnRandomize == false,
                  report.threads == 1, report.visits == 2, report.nodes == nil, report.skill == nil,
                  report.scores.map(\.level) == [.ultimate],
                  report.skip == first.skip + count
            else { throw Failure("Expected consecutive Ultimate runs against the same two-visit KataGo") }
            count += report.pairs
        }
        guard (32...5000).contains(count) else { throw Failure("Expected 32–5000 opening pairs") }
        var results: [Pair] = []
        _ = try verify(parts) { results += $0 }
        let target: Int
        switch first.game.goSize {
        case .nine: target = 75
        case .thirteen: target = 65
        case .nineteen: target = 60
        }
        let score = ExternalScore(level: .ultimate, pairs: results, native: [], engine: [])
        let games = 2 * results.count
        let summary = "\(first.game.rawValue) skip \(first.skip) pairs \(results.count) " +
            "\(score.wins)/\(score.draws)/\(score.losses) W/D/L " +
            String(format: "%.1f%% [%.1f, %.1f] Black/White %.1f/%.1f, target %d%%",
                   100 * Double(score.wins) / Double(games), 100 * score.lower95, 100 * score.upper95,
                   100 * score.firstScore, 100 * score.secondScore, target)
        let build = first.nativeSHA256 ?? "legacy-unverified"
        return (summary + " native \(build)", score.wins * 100 >= target * games)
    }
}

// The experiment compares each result with the exact frozen opening and seat.
// Reuse the external verifier for seed generation, profile checks and replay hashes.
extension ExternalReport {
    static func xiangqiControls(_ paths: [String], classicalSHA256: String) throws -> [(ExternalReport, [Pair])] {
        let runs = try loadRuns(paths, allowLegacy: false)
        guard let first = runs.first?.0 else { throw Failure("Missing Xiangqi controls") }
        var offset = first.skip
        for (report, _) in runs {
            guard report.nativeSHA256 == classicalSHA256 else {
                throw Failure("Expected the frozen classical Xiangqi build " + classicalSHA256)
            }
            guard report.game == .xiangqi, report.engine == .fairy,
                  report.networkSHA256 == ExternalOptions.networkHash(for: .xiangqi),
                  report.nodes == first.nodes, [1000, 40_000].contains(report.nodes ?? 0),
                  report.skill == 20, report.scores.map(\.level) == [.ultimate],
                  report.binarySHA256 == first.binarySHA256, report.name == first.name, report.skip == offset
            else { throw Failure("Expected consecutive matching Xiangqi Ultimate controls") }
            offset += report.pairs
        }
        var batches: [[Pair]] = []
        _ = try verify(runs) { batches.append($0) }
        return Array(zip(runs.map(\.0), batches))
    }
}
