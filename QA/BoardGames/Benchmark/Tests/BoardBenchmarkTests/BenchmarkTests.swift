import JunqiCore
import XCTest
@testable import BoardBenchmark

final class BenchmarkTests: XCTestCase {
    func testBlockedRailDoesNotEnableTheExpertHeatNotice() throws {
        let cases: [(UInt64, [(Int, Int)], Int, Int)] = [
            (7, [(31,36), (32,38), (30,32), (32,31)], 30, 32),
            (237, [(35,36), (44,48), (40,46), (30,40), (48,42), (36,35), (47,48), (42,47), (31,25)], 20, 30)
        ]
        for (seed, moves, start, end) in cases {
            var rng = Generator(seed: seed)
            var game = try rng.junqi(.hidden).position
            for (index, move) in moves.enumerated() {
                XCTAssertTrue(game.play(.move(from: move.0, to: move.1), by: 0))
                if index + 1 < moves.count {
                    XCTAssertTrue(game.play(try XCTUnwrap(game.computerMove(difficulty: .expert)), by: 1))
                }
            }
            let human = game.view(for: 0)
            XCTAssertEqual(human.turn, 1)
            XCTAssertEqual(human.pieces[start]?.owner, 1)
            XCTAssertNil(human.pieces[start]?.rank)
            XCTAssertNil(human.pieces[end])
            XCTAssertFalse(game.view(for: 1).targets(from: start).contains(end))
            XCTAssertFalse(human.canUseSearchBudget(at: .expert), "Seed \(seed)")
        }
    }

    func testHumanRetracingAQuietRouteDoesNotEnableTheExpertHeatNotice() throws {
        var rng = Generator(seed: 1)
        var game = try rng.junqi(.hidden).position
        for (from, to) in [(31, 36), (36, 31)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: 0))
            XCTAssertFalse(game.view(for: 0).canUseSearchBudget(at: .expert))
            XCTAssertTrue(game.play(try XCTUnwrap(game.computerMove(difficulty: .expert)), by: 1))
        }
        let human = game.view(for: 0)
        XCTAssertTrue(human.targets(from: 31).contains(36))
        XCTAssertFalse(human.canUseSearchBudget(at: .expert))
        // The same position can enable a retry for a computer controlling seat zero.
        XCTAssertTrue(game.view(for: 1).canUseSearchBudget(at: .expert))
    }

    func testOptions() throws {
        XCTAssertEqual(try Options([]).games.count, 6)
        XCTAssertEqual(try Options(["--games", "all"]).games, Mode.allCases)
        for args in [["--pairs", "0"], ["--pairs", "8", "--check"], ["--skip", "-1"],
                     ["--games", "go"], ["--games", "flip,flip"], ["--match", "easy"], ["--extra"]] {
            XCTAssertThrowsError(try Options(args))
        }
    }

    func testExpertIsMatchedAgainstHardInEveryMode() throws {
        let expert = try Options(["--match", "expert"])
        XCTAssertEqual(expert.games, Mode.standard)
        XCTAssertEqual(try Options(["--skip", "5120"]).skip, 5120)
        XCTAssertThrowsError(try Options(["--skip", "45001"]))
        XCTAssertEqual(expert.matchups, [.expert])
        XCTAssertEqual(Matchup.expert.higher, .expert)
        XCTAssertEqual(Matchup.expert.lower, .hard)
        XCTAssertEqual(try Options(["--games", "all", "--match", "expert"]).games, Mode.allCases)

        let options = try Options(["--pairs", "1"])
        for mode in Mode.allCases {
            let stats = try Tournament(game: mode, options: options, log: nil).run(
                opening: { _ in try Opening(0, layout: 0) }, turn: { $0 == 0 ? 0 : nil },
                seat: { $0 }, winner: { _ in 0 }, move: { _, _ in 1 },
                play: { state, _, _ in state += 1; return true }
            )
            let expected: [Matchup] = [.medium, .hard, .expert, .ultimate]
            XCTAssertEqual(stats.map(\.matchup), expected)
        }
    }

    func testTargetIsInclusiveAndSeparateFromOrdering() throws {
        let options = try Options(["--pairs", "40", "--check-target"])
        XCTAssertThrowsError(try Options(["--pairs", "31", "--check-target"]))
        for wins in [23, 24, 30, 31] {
            let pairs = (1...40).map { i in
                let result: Result = i <= wins ? .win : .loss
                return Pair(seed: i, higherFirst: result, higherSecond: result)
            }
            let stats = Stats(game: .go9, matchup: .expert, pairs: pairs, times: [:])
            XCTAssertEqual(options.accepts(stats), wins == 24 || wins == 30)
        }
    }

    func testProgressionUsesSeparateInclusiveBands() throws {
        let flags = ["--games", "all", "--check-progression"]
        XCTAssertThrowsError(try Options(flags + ["--check-target"]))
        XCTAssertThrowsError(try Options(flags + ["--pairs", "31"]))
        let options = try Options(flags + ["--pairs", "40"])
        XCTAssertEqual(options.games, Mode.allCases)
        for match in Matchup.allCases {
            let outer = match == .medium || match == .ultimate
            let limits = outer ? 28...34 : 26...32
            for wins in [limits.lowerBound - 1, limits.lowerBound, limits.upperBound, limits.upperBound + 1] {
                let pairs = (1...40).map { i in
                    let result: Result = i <= wins ? .win : .loss
                    return Pair(seed: i, higherFirst: result, higherSecond: result)
                }
                let stats = Stats(game: .chess, matchup: match, pairs: pairs, times: [:])
                XCTAssertEqual(options.accepts(stats), limits.contains(wins))
            }
        }
    }

    func testUltimateTargetAndLatency() throws {
        let options = try Options(["--games", "all", "--match", "ultimate", "--check-target"])
        XCTAssertEqual(options.matchups, [.ultimate])
        XCTAssertEqual(Matchup.ultimate.higher, .ultimate)
        XCTAssertEqual(Matchup.ultimate.lower, .expert)
        for wins in [74, 75, 100] {
            let pairs = (1...100).map { i in
                let result: Result = i <= wins ? .win : .loss
                return Pair(seed: i, higherFirst: result, higherSecond: result)
            }
            let stats = Stats(game: .chess, matchup: .ultimate, pairs: pairs,
                              times: [.ultimate: [3_000_000, 1_000_000, 2_000_000]])
            XCTAssertEqual(options.accepts(stats), wins >= 75)
            XCTAssertEqual(stats.higherMedianMS, 2)
            XCTAssertEqual(stats.higherMaxMS, 3)
        }
    }

    func testGoColorCheckIsTwoSidedAndUsesPairedDifferences() throws {
        let options = try Options(["--games", "go9,star2", "--max-go-gap", "15"])
        for args in [["--max-go-gap", "-1"], ["--max-go-gap", "101"],
                     ["--games", "star2", "--max-go-gap", "0"], ["--max-go-gap", "10", "--pairs", "1"]] {
            XCTAssertThrowsError(try Options(args))
        }
        for first in [true, false] {
            let pairs = (1...40).map {
                Pair(seed: $0, higherFirst: first ? .win : .loss, higherSecond: first ? .loss : .win)
            }
            let stats = Stats(game: .go9, matchup: .hard, pairs: pairs, times: [:])
            XCTAssertEqual(stats.seatDifference, first ? 1 : -1)
            XCTAssertEqual(stats.seatDifferenceLower95, stats.seatDifference)
            XCTAssertEqual(stats.seatDifferenceUpper95, stats.seatDifference)
            XCTAssertFalse(options.accepts(stats))
            XCTAssertTrue(options.accepts(Stats(game: .star2, matchup: .hard, pairs: pairs, times: [:])))
            var boundary = Array(pairs.prefix(6))
            boundary += (7...40).map { Pair(seed: $0, higherFirst: .win, higherSecond: .win) }
            XCTAssertTrue(options.accepts(Stats(game: .go9, matchup: .hard, pairs: boundary, times: [:])))
        }
    }

    func testScoreAndIntervalResampleWholePairs() {
        let pairs = (1...16).map { Pair(seed: $0, higherFirst: .win, higherSecond: .loss) }
        let stats = Stats(game: .chess, matchup: .hard, pairs: pairs, times: [.hard: [500_000, 1_000_000]])
        XCTAssertEqual(stats.firstScore, 1)
        XCTAssertEqual(stats.secondScore, 0)
        XCTAssertEqual(stats.lower95, 0.5)
        XCTAssertEqual(stats.upper95, 0.5)
        XCTAssertEqual(stats.higherP95ms, 1)
        XCTAssertEqual(Pair(seed: 1, higherFirst: .draw, higherSecond: .win).score, 0.75)
        XCTAssertEqual(Pair(seed: 1, higherFirst: .other, higherSecond: .loss).score, 0.25)
    }

    func testDealsRepeatAndSkippedPositionsDoNotOverlap() throws {
        for mode in Mode.allCases {
            var a = Generator(seed: 42), b = a
            switch mode {
            case .go9, .go13, .go19:
                let size: Int = mode == .go9 ? 9 : mode == .go13 ? 13 : 19
                XCTAssertEqual(try a.go(.init(rawValue: size)!).key, try b.go(.init(rawValue: size)!).key)
            case .chess: XCTAssertEqual(try a.chess().key, try b.chess().key)
            case .xiangqi: XCTAssertEqual(try a.xiangqi().key, try b.xiangqi().key)
            case .gomoku: XCTAssertEqual(try a.gomoku().key, try b.gomoku().key)
            case .star2, .star3, .star4, .star6:
                let n = Int(mode.rawValue.suffix(1))!
                XCTAssertEqual(try a.star(n).key, try b.star(n).key)
            default:
                XCTAssertEqual(try a.junqi(.init(rawValue: mode.rawValue)!).key,
                               try b.junqi(.init(rawValue: mode.rawValue)!).key)
            }
        }
        let full = try Mode.flip.run(Options(["--pairs", "5"]))
        let tail = try Mode.flip.run(Options(["--pairs", "2", "--skip", "3"]))
        XCTAssertEqual(full[0].pairs.map(\.seed), full[1].pairs.map(\.seed))
        XCTAssertEqual(Array(full[1].pairs.suffix(2)).map(\.seed), tail[1].pairs.map(\.seed))
    }

    func testFlipUltimateDoesNotRevealTheKnownAttackerBesideItsFlag() throws {
        var generator = Generator(seed: 13_720)
        var game = JunqiGame(variant: .flip, using: &generator)
        for _ in 0..<93 {
            let seat = try XCTUnwrap(game.turn)
            let move = try XCTUnwrap(game.computerMove(difficulty: seat == 0 ? .expert : .easy))
            XCTAssertTrue(game.play(move, by: seat))
        }
        game = try JSONDecoder().decode(JunqiGame.self, from: JSONEncoder().encode(game))
        let view = game.view(for: 1)
        XCTAssertEqual(view.board.points.filter(view.canFlip), [59])
        var trap = game
        XCTAssertTrue(trap.play(.flip(59), by: 1))
        XCTAssertTrue(trap.play(.move(from: 59, to: 58), by: 0))
        XCTAssertEqual(trap.result, .win(0))

        let defense = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        XCTAssertTrue(game.play(defense, by: 1))
        let reply = game.view(for: 0)
        for p in reply.board.points {
            var replies = reply.targets(from: p).map { JunqiMove.move(from: p, to: $0) }
            if reply.canFlip(p) { replies.append(.flip(p)) }
            for move in replies {
                var end = game
                XCTAssertTrue(end.play(move, by: 0))
                XCTAssertNotEqual(end.result, .win(0))
            }
        }
    }

    func testLargeGoEndgameFinishesFromBothSeats() throws {
        // These openings led to prolonged invasions during calibration.
        // Skip counts distinct layouts, so later seeds can have a lower index.
        for (skip, seed) in [(1, 2), (12, 13), (16, 17), (1586, 1623)] {
            let options = try Options(["--skip", String(skip), "--pairs", "1", "--match", "medium"])
            let stats = try XCTUnwrap(Mode.go19.run(options).first)
            XCTAssertEqual(stats.pairs.first?.seed, seed)
            XCTAssertEqual(stats.wins + stats.losses, 2)
        }
    }

    func testMissingOrRejectedMoveFailsTheTournament() throws {
        let options = try Options(["--pairs", "1", "--match", "hard"])
        let tournament = Tournament(game: .star2, options: options, log: nil)
        for answer in [nil, 1] as [Int?] {
            XCTAssertThrowsError(try tournament.run(
                opening: { _ in try Opening(0, layout: 0) }, turn: { _ in 0 }, seat: { $0 },
                winner: { _ in nil }, move: { _, _ in answer }, play: { _, _, _ in false }
            )) { error in
                XCTAssertTrue(String(describing: error).contains("Illegal or missing decision 1"))
            }
        }
    }

    func testPartnersShareDifficultyAndScore() throws {
        let options = try Options(["--pairs", "1", "--match", "hard"])
        let tournament = Tournament(game: .teamHidden, options: options, log: nil)
        var levels: [String] = []
        let result = try tournament.run(
            opening: { _ in try Opening(0, layout: 0) },
            turn: { $0 < 4 ? $0 : nil }, seat: { $0 % 2 }, winner: { _ in 2 },
            move: { _, level in levels.append(level.rawValue); return 1 },
            play: { state, step, _ in state += step; return true }
        )
        XCTAssertEqual(levels, ["hard", "medium", "hard", "medium", "medium", "hard", "medium", "hard"])
        XCTAssertEqual(result.first?.firstScore, 1)
        XCTAssertEqual(result.first?.secondScore, 0)
    }

    func testPairedLogContainsSameOpeningAndExchangedSeats() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let opts = try Options(["--games", "flip", "--pairs", "1", "--match", "hard", "--output", dir.path])
        XCTAssertTrue(try BoardBenchmark.run(opts))
        XCTAssertThrowsError(try BoardBenchmark.run(opts))
        let log = try String(contentsOf: dir.appendingPathComponent("replays.jsonl"), encoding: .utf8)
        let rows = try log.split(separator: "\n").map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? NSDictionary)
        }
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0]["initial"] as? NSDictionary, rows[1]["initial"] as? NSDictionary)
        XCTAssertEqual(rows[0]["higherSeat"] as? Int, 0)
        XCTAssertEqual(rows[1]["higherSeat"] as? Int, 1)
    }
}
