import Foundation
import XCTest
import XiangqiCore
@testable import BoardBenchmark

final class XiangqiTrialTests: XCTestCase {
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
}
