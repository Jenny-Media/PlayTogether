import ChessCore
import XCTest
@testable import BoardBenchmark

final class BeginnerTests: XCTestCase {
    func testChessLearnerTakesEnPassantOnAnEmptyDestination() throws {
        // e4 h6 e5 d5. The only capture is exd6 en passant.
        var game = ChessGame()
        for (from, to) in [(52,36), (15,23), (36,28), (11,27)] {
            let move = ChessMove(from: .init(row: from / 8, column: from % 8),
                                 to: .init(row: to / 8, column: to % 8))
            XCTAssertTrue(game.play(move, by: try XCTUnwrap(game.turn)))
        }
        let capture = ChessMove(from: .init(row: 3, column: 4), to: .init(row: 2, column: 3))
        XCTAssertTrue(game.legalMoves.allSatisfy { game.piece(at: $0.to) == nil })
        XCTAssertEqual(game.enPassantTarget, capture.to)
        for seed in 1...8 {
            var rng = Generator(seed: UInt64(seed))
            XCTAssertEqual(rng.simple(game), capture)
        }
    }

    func testLearnerRunsCannotBeMistakenForProgressionChecks() throws {
        for flags in [["--check"], ["--check-target"], ["--match", "medium"], ["--max-go-gap", "15"]] {
            XCTAssertThrowsError(try BeginnerTrial(flags))
        }
        XCTAssertThrowsError(try BeginnerTrial(["--games", "invalid"]))
        XCTAssertThrowsError(try BeginnerTrial(["--pairs", "0"]))
    }

    func testEverySeatRotatesAndControlScoresExactlyOneWinPerRace() throws {
        let trial = try BeginnerTrial(["--pairs", "1"])
        for mode in [Mode.star3, .teamHidden] {
            let games = try trial.play(mode)
            let count = mode == .star3 ? 3 : 4
            XCTAssertEqual(games.count, count * 6)
            for probe in Probe.allCases {
                let rows = games.filter { $0.probe == probe && $0.opponent == .easy }
                XCTAssertEqual(rows.map(\.seat), Array(0..<count))
            }
            let control = games.filter { $0.probe == .easy && $0.opponent == .easy }
            let total = control.map(\.result.points).reduce(0, +)
            if mode == .teamHidden {
                XCTAssertEqual(total, 2)
                XCTAssertEqual(control[0].result, control[2].result)
                XCTAssertEqual(control[1].result, control[3].result)
            } else {
                XCTAssertEqual(total, control[0].result == .draw ? 1.5 : 1)
            }
        }
    }

    func testNormalStartHasNoRepeatedControlAndShardsReproduce() throws {
        let trial = try BeginnerTrial(["--pairs", "2", "--from-start"])
        let later = try BeginnerTrial(["--pairs", "1", "--skip", "1", "--from-start"])
        for mode in [Mode.go9, .gomoku, .flip] {
            let rows = try trial.play(mode)
            XCTAssertEqual(rows.count, 16)
            XCTAssertFalse(rows.contains { $0.probe == .easy })
            XCTAssertTrue(rows.filter { $0.probe == .simple }.allSatisfy { $0.simpleDecisions == $0.decisions })
            XCTAssertEqual(try later.play(mode), rows.filter { $0.seed == 2 })
        }
    }
}
