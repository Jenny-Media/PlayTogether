import XCTest
@testable import BoardBenchmark

final class BenchmarkTests: XCTestCase {
    func testOptions() throws {
        XCTAssertEqual(try Options([]).games.count, 6)
        XCTAssertEqual(try Options(["--games", "all"]).games, Mode.allCases)
        for args in [["--pairs", "0"], ["--pairs", "8", "--check"], ["--skip", "-1"],
                     ["--games", "go"], ["--games", "flip,flip"], ["--match", "easy"], ["--extra"]] {
            XCTAssertThrowsError(try Options(args))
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
