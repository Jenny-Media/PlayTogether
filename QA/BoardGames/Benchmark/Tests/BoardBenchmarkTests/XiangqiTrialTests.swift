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

    func testReportRequiresIndependentClassicalIdentityAndDistinctCandidate() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let base = root.appendingPathComponent("control")
        let trial = root.appendingPathComponent("trial")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: trial, withIntermediateDirectories: false)

        // Use the same legal histories throughout. Only the build identities change.
        var generator = Generator(seed: 1)
        let start = try generator.xiangqi().position
        var end = start
        while let side = end.turn {
            let move = try XCTUnwrap(end.legalMoves.first)
            guard end.play(move, by: side) else { return XCTFail("Illegal fixture move") }
        }
        let plies = end.moves.count - start.moves.count
        let encoder = JSONEncoder()
        var controls = Data(), trials = Data()
        func result(_ side: XiangqiSide) -> Result {
            end.winner.map { $0 == side ? .win : .loss } ?? .draw
        }
        for (seat, side) in [XiangqiSide.red, .black].enumerated() {
            let replay = ExternalReplay(game: .xiangqi, seed: 1, level: .ultimate, nativeSeat: seat,
                                        result: result(side), initial: start, final: end)
            controls.append(try encoder.encode(replay))
            controls.append(10)
        }
        for opponent in XiangqiTrial.Opponent.allCases {
            for side in [XiangqiSide.red, .black] {
                let n = (plies + (side == .red ? 1 : 0)) / 2
                let game = XiangqiTrial.Record(seed: 1, opponent: opponent, candidate: side, initial: start,
                                               final: end, candidateNS: Array(repeating: 1, count: n),
                                               opponentNS: Array(repeating: 1, count: plies - n))
                trials.append(try encoder.encode(game))
                trials.append(10)
            }
        }
        try controls.write(to: base.appendingPathComponent("replays.jsonl"))
        try trials.write(to: trial.appendingPathComponent("replays.jsonl"))
        let name = "Fairy-Stockfish fixture"
        let fairy = String(repeating: "f", count: 64)
        let network = try XCTUnwrap(ExternalOptions.networkHash(for: .xiangqi))
        let pair = Pair(seed: 1, higherFirst: result(.red), higherSecond: result(.black))
        let score = ExternalScore(level: .ultimate, pairs: [pair], native: [], engine: [])
        func writeControl(_ hash: String) throws {
            let report = ExternalReport(game: .xiangqi, engine: .fairy, name: name, binarySHA256: fairy,
                                        networkSHA256: network, threads: 1, pairs: 1, skip: 0, nodes: 1000,
                                        visits: nil, skill: 20, nnRandomize: nil, scores: [score],
                                        nativeSHA256: hash, replaySHA256: ExternalOptions.checksum(controls))
            try encoder.encode(report).write(to: base.appendingPathComponent("scores.json"))
        }
        let candidate = String(repeating: "a", count: 64)
        let manifest = XiangqiTrial.Manifest(skip: 0, pairs: 1, fairyName: name, fairySHA256: fairy,
                                             networkSHA256: network, nativeSHA256: candidate,
                                             replaySHA256: ExternalOptions.checksum(trials), nodes: 1000,
                                             threads: 1, skill: 20)
        try encoder.encode(manifest).write(to: trial.appendingPathComponent("manifest.json"))
        let paths = [base.path, trial.path]
        try writeControl(XiangqiTrial.archivedClassicalSHA256)
        XCTAssertNoThrow(try XiangqiTrial.report(paths))
        let rebuilt = String(repeating: "b", count: 64)
        try writeControl(rebuilt)
        XCTAssertThrowsError(try XiangqiTrial.report(paths))
        XCTAssertThrowsError(try XiangqiTrial.report(["--classical-sha256", "bad"] + paths))
        XCTAssertNoThrow(try XiangqiTrial.report(["--classical-sha256", rebuilt] + paths))
        try writeControl(candidate)
        XCTAssertThrowsError(try XiangqiTrial.report(["--classical-sha256", candidate] + paths))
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
