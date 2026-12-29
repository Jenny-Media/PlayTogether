import Foundation
import XCTest
import XiangqiCore
@testable import BoardBenchmark

final class XiangqiTrialTests: XCTestCase {
    func testRejectsUnknownOrTruncatedNetworks() {
        XCTAssertThrowsError(try XiangqiNetwork(data: Data(count: 108)))
        XCTAssertThrowsError(try XiangqiNetwork(data: Data(count: 11_261_932)))
    }

    func testTrialRequiresNetworkAndFreezesFairySettings() throws {
        let base = ["--binary", "fairy", "--output", "new"]
        XCTAssertThrowsError(try XiangqiTrial(base))
        let valid = base + ["--network", "net"]
        let trial = try XiangqiTrial(valid)
        XCTAssertEqual(trial.options.skill, 20)
        XCTAssertEqual(trial.options.budget, 1000)
        XCTAssertEqual(try XiangqiTrial(valid + ["--nodes", "40000"]).options.budget, 40_000)
        for flag in ["--nodes", "--skill", "--game", "--level"] {
            XCTAssertThrowsError(try XiangqiTrial(valid + [flag, "1"]))
        }
    }

    private func position(_ history: String) throws -> XiangqiGame {
        var game = XiangqiGame()
        for move in history.split(separator: " ") {
            let d = move.compactMap(\.wholeNumberValue)
            let action = XiangqiMove(from: .init(row: d[0], column: d[1]), to: .init(row: d[2], column: d[3]))
            let side = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(action, by: side))
        }
        return game
    }

    func testReportChecksMatchedGames() throws {
        let initial = try position("9080 2124 6656 2464")
        let mate = try position("9080 2124 6656 2464 5646 2757 4636 5754")
        let record = XiangqiTrial.Record(seed: 3, opponent: .fairy, candidate: .black, initial: initial,
                                         final: mate, candidateNS: [1, 2], opponentNS: [3, 4])
        XCTAssertEqual(try record.validate(seed: 3, opening: initial, opponent: .fairy, side: .black), .win)
        XCTAssertThrowsError(try record.validate(seed: 3, opening: initial, opponent: .ultimate, side: .black))
        XCTAssertThrowsError(try record.validate(seed: 3, opening: initial, opponent: .fairy, side: .red))
        XCTAssertThrowsError(try record.validate(seed: 4, opening: initial, opponent: .fairy, side: .black))
        XCTAssertThrowsError(try record.validate(seed: 3, opening: .init(), opponent: .fairy, side: .black))
        var agreed = try position("9080 2124 6656 2464 5646 2757 4636")
        XCTAssertTrue(agreed.agreeDraw())
        let bad = XiangqiTrial.Record(seed: 3, opponent: .fairy, candidate: .black, initial: initial,
                                      final: agreed, candidateNS: [1], opponentNS: [2, 3])
        XCTAssertThrowsError(try bad.validate(seed: 3, opening: initial, opponent: .fairy, side: .black))
    }

    func testCC0ReferenceEvaluations() throws {
        guard let path = ProcessInfo.processInfo.environment["XIANGQI_CC0"] else {
            throw XCTSkip("Set XIANGQI_CC0 to the pinned file for the inference test")
        }
        let model = try XiangqiNetwork(data: Data(contentsOf: URL(fileURLWithPath: path)))
        // Both sides in each of the eight material buckets. Values are the
        // raw, side-to-move NNUE scores, before any engine-specific scaling.
        // Check against the red-relative NNUE line of Fairy's eval, not its
        // final search evaluation. One pawn here is 208 model units.
        let fixtures: [(String, XiangqiSide, Int, Double)] = [
            ("9/4k4/5R3/9/9/8n/9/9/9/5K3", .red, 2831, 13.61),
            ("4k4/9/5R3/9/9/8n/9/9/9/5K3", .black, -2553, 12.27),
            ("4kaR2/9/5a3/7n1/9/P8/9/4p4/9/5K3", .red, 1523, 7.32),
            ("4ka3/9/5a3/7n1/9/P8/9/4p1R2/9/5K3", .black, -1193, 5.74),
            ("4k1b2/4a2N1/4ba3/9/9/P8/3np4/8R/9/2nK5", .red, 882, 4.24),
            ("4k1b2/4a2N1/4ba3/9/9/P8/3np4/2R6/9/2nK5", .black, -622, 2.99),
            ("3a1a3/4k4/4b4/p5p1P/9/P8/2r3P1n/B7r/9/3AKA3", .red, -2963, -14.25),
            ("3a1a3/4k4/4b4/p5p1P/9/P8/2r3P1n/8r/9/2BAKA3", .black, 2682, -12.89),
            ("3aka3/9/4b4/p5p2/7n1/9/P1P3P1P/N3r3N/3rA3R/2B1KA3", .red, -1488, -7.15),
            ("3aka3/9/4b4/p5p2/7n1/9/P1P3P1P/4r3N/3rA3R/1NB1KA3", .black, 1850, -8.89),
            ("2b1kab2/4a4/4c4/p1R3p2/7n1/9/P1P3P1P/Nr2B3N/3rA3R/2B1KA3", .red, -1528, -7.35),
            ("2b1kab2/4a4/6c2/p1R3p2/7n1/9/P1P1r1P1P/Nr6N/4A3R/2BK1AB2", .black, 990, -4.76),
            ("r1bakabr1/9/6c1n/p1p1C1p2/9/9/P1P1c1P1P/N7N/9/R1BAKAB1R", .red, -603, -2.90),
            ("r1bakabr1/9/6c1n/p1p1C1p2/9/9/P1P1c1P1P/N7N/8R/R1BAKAB2", .black, 788, -3.79),
            ("rnbakabnr/9/1c5c1/p1p1p1p1p/9/9/P1P1P1P1P/1C5C1/9/RNBAKABNR", .red, 106, 0.51),
            ("rnbakabnr/9/1c5c1/p1p1p1p1p/9/9/P1P1P1P1P/1C3C3/9/RNBAKABNR", .black, 30, -0.14),
        ]
        let pieces: [Character: XiangqiKind] = [
            "r": .chariot, "n": .horse, "b": .elephant, "a": .advisor,
            "k": .general, "c": .cannon, "p": .soldier,
        ]
        for (board, side, expected, reference) in fixtures {
            var cells: [XiangqiPiece?] = []
            for symbol in board where symbol != "/" {
                if let count = symbol.wholeNumberValue {
                    cells += Array(repeating: nil, count: count)
                } else {
                    let kind = try XCTUnwrap(pieces[Character(symbol.lowercased())])
                    cells.append(XiangqiPiece(side: symbol.isUppercase ? .red : .black, kind: kind))
                }
            }
            XCTAssertEqual(cells.count, 90)
            let score = model.evaluate(cells, side)
            XCTAssertEqual(score, expected, board)
            XCTAssertEqual(Double(side == .red ? score : -score) / 208, reference, accuracy: 0.0051, board)
        }
        // From the existing forced-defense suite. Only moving the general survives.
        let game = try position("9080 2124 6656 2464 5646 2757")
        XCTAssertEqual(model.move(game), XiangqiMove(from: .init(row: 9, column: 4), to: .init(row: 8, column: 4)))
        let mate = try position("9080 2124 6656 2464 5646 2757 4636 5754")
        XCTAssertNil(model.move(mate))
    }
}
