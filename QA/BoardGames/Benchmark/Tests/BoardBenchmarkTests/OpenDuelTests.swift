import JunqiCore
import XCTest
@testable import BoardBenchmark

final class OpenDuelTests: XCTestCase {
    // Replay a fixed prefix rather than depending on earlier choices by
    // either player. Use the host rules as the oracle for terminal replies.
    private func position(seed: UInt64, moves: [(Int, Int)]) throws -> JunqiGame {
        var rng = Generator(seed: seed)
        var game = try rng.junqi(.open).position
        for (from, to) in moves {
            let seat = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(.move(from: from, to: to), by: seat))
        }
        XCTAssertEqual(game.turn, 1)
        return game
    }

    private func winningReplies(to move: JunqiMove, in game: JunqiGame) -> [JunqiMove] {
        var next = game
        guard next.play(move, by: 1) else { XCTFail("Illegal choice"); return [] }
        let view = next.view(for: 0)
        var wins = [JunqiMove]()
        for from in view.board.points {
            for to in view.targets(from: from) {
                var end = next
                let reply = JunqiMove.move(from: from, to: to)
                XCTAssertTrue(end.play(reply, by: 0))
                if end.result == .win(0) { wins.append(reply) }
            }
        }
        return wins
    }

    private func checkDefense(_ game: JunqiGame) throws {
        let medium = try XCTUnwrap(game.computerMove(difficulty: .medium))
        let hard = try XCTUnwrap(game.computerMove(difficulty: .hard))
        let expert = try XCTUnwrap(game.computerMove(difficulty: .expert))
        XCTAssertEqual(winningReplies(to: medium, in: game), [])
        XCTAssertEqual(winningReplies(to: hard, in: game), [])
        XCTAssertEqual(winningReplies(to: expert, in: game), [])
    }

    func testQuietCampEntryCanImmobilizeTheDefender() throws {
        let game = try position(seed: 251, moves: [
            (34, 29), (25, 21), (30, 36), (20, 35), (36, 35), (26, 25), (35, 25), (15, 11),
            (25, 10), (24, 23), (29, 19), (18, 17), (10, 15), (28, 29), (19, 29), (8, 13),
            (15, 16), (21, 25), (16, 15), (25, 26), (15, 21), (11, 10), (21, 26), (10, 35),
            (26, 27), (7, 11), (41, 36), (35, 20), (27, 21), (20, 10), (36, 30), (11, 15),
            (30, 15), (10, 11), (29, 27), (13, 19), (39, 28), (19, 29), (44, 29), (14, 13),
            (40, 20), (22, 27), (45, 25), (23, 28), (27, 23), (6, 7), (50, 30), (7, 8),
            (52, 48), (8, 6), (25, 28), (12, 7), (29, 14), (13, 12), (14, 13), (17, 16),
            (23, 17), (7, 8), (21, 16), (6, 7), (49, 14)
        ])
        XCTAssertEqual(winningReplies(to: .move(from: 11, to: 6), in: game),
                       [.move(from: 15, to: 11), .move(from: 16, to: 11)])
        try checkDefense(game)
    }

    func testEqualTradeCanRemoveTheLastMobileUnit() throws {
        let game = try position(seed: 133, moves: [
            (32, 38), (19, 23), (34, 29), (7, 13), (29, 28), (23, 29), (39, 29), (24, 23),
            (28, 27), (13, 19), (44, 48), (19, 44), (49, 44), (26, 21), (27, 25), (14, 39),
            (25, 20), (9, 34), (20, 15), (10, 11), (15, 16), (12, 13), (33, 34), (34, 29),
            (16, 17), (11, 15), (31, 34), (29, 28), (44, 39), (6, 11), (17, 22), (11, 17),
            (22, 27), (15, 30), (34, 30), (13, 19), (30, 34), (21, 20), (27, 25), (19, 29),
            (40, 36), (2, 7), (50, 46), (7, 13), (41, 42), (4, 9), (35, 30), (9, 24),
            (30, 33), (17, 21), (25, 20), (21, 27), (45, 30), (18, 17), (20, 21), (13, 18),
            (30, 10), (17, 13), (21, 17), (27, 21), (10, 11), (21, 22), (34, 29), (18, 19),
            (39, 29), (22, 27), (37, 32), (27, 21), (32, 27), (28, 29), (27, 29), (23, 28),
            (29, 24), (19, 23), (24, 29), (28, 20), (29, 25), (20, 25), (43, 44), (23, 24),
            (44, 29), (13, 18), (29, 23), (24, 34), (38, 32), (18, 19), (23, 19), (34, 19),
            (17, 13), (19, 24), (25, 10), (24, 29), (10, 25), (29, 19), (42, 38), (21, 17),
            (38, 34), (17, 23), (34, 19), (23, 24), (47, 42)
        ])
        XCTAssertEqual(winningReplies(to: .move(from: 24, to: 19), in: game), [.move(from: 13, to: 19)])
        try checkDefense(game)
    }

    func testMediumUsesAProtectedCamp() throws {
        let game = try position(seed: 1, moves: [
            (35, 36), (29, 34), (36, 35), (34, 33), (35, 36), (27, 32), (36, 35), (19, 23),
            (35, 36), (7, 13), (36, 35), (15, 21), (35, 36), (21, 27), (36, 35), (5, 11),
            (35, 36), (11, 17), (36, 35), (14, 19), (35, 36), (16, 21), (36, 35), (9, 14),
            (35, 36), (4, 9), (36, 35), (10, 11), (35, 36), (11, 16), (36, 35), (0, 5),
            (35, 36), (5, 11), (36, 35)
        ])
        let move = JunqiMove.move(from: 32, to: 38)
        XCTAssertEqual(game.computerMove(difficulty: .medium), move)
        var next = game
        XCTAssertTrue(next.play(move, by: 1))
        let view = next.view(for: 0)
        XCTAssertFalse(view.board.points.contains { view.targets(from: $0).contains(38) })
    }

    func testMediumBreaksAPassiveShuttle() throws {
        var rng = Generator(seed: 1)
        var game = try rng.junqi(.open).position
        while let seat = game.turn {
            if seat == 0 {
                let shuttle = game.moveCount.isMultiple(of: 4)
                    ? JunqiMove.move(from: 35, to: 36) : .move(from: 36, to: 35)
                if game.play(shuttle, by: seat) { continue }
                // Medium has interrupted the shuttle. Keep playing from
                // the rear to check that a different cycle doesn't replace it.
                let view = game.view(for: seat)
                let legal = view.board.points.flatMap { p in view.targets(from: p).map { (p, $0) } }
                let rear = legal.filter { $0.0 >= 35 && $0.1 >= 35 && view.pieces[$0.1] == nil }
                let (from, to) = try rear.isEmpty ? XCTUnwrap(legal.first) : rng.pick(rear)
                guard game.play(.move(from: from, to: to), by: seat) else { return XCTFail("Illegal reply") }
            } else {
                let move = try XCTUnwrap(game.computerMove(difficulty: .medium))
                guard game.play(move, by: seat) else { return XCTFail("Illegal choice") }
            }
        }
        XCTAssertEqual(game.result, .win(1))
    }
}
