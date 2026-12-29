@testable import BoardKit
import XCTest
@testable import ChessCore

final class ChessResultsTests: XCTestCase {
    func testOnlyDefenseSurvivesLimitedSearch() throws {
        var game = ChessGame()
        game.play("c2c3 b8a6 b2b4 d7d6 h2h3 e8d7 d1c2 d7e6 f2f3 h7h5 c2h7 d8e8 f3f4 c7c6 g2g4")
        game.play("e6d5 d2d4 a6b4 f4f5 h8h7 h1h2 a7a5 e2e4 d5e4 f1g2 e4d3 b1a3 e7e5 e1f1 c8e6")
        game.play("a3b1 f7f6 c1g5 c6c5 g5e3 b7b5 e3h6 e8f7 g1e2 e5d4 g2f3 a8a7 h6f4 h7h8 b1a3")
        let restored = try game.restored()
        game.play("f8e7 a1d1")
        XCTAssertEqual(game.finish, .checkmate)
        let defense = move("e6b3")
        for level in [ChessDifficulty.hard, .expert, .ultimate] {
            XCTAssertEqual(restored.computerMove(difficulty: level), defense)
        }
        // Effective Hard budgets on critical heat, serious heat and low power,
        // plus Expert on critical heat and the nominal Hard budget.
        for nodes in [137, 275, 550, 687, 1_100] {
            let nominal = PracticeBudget(thermalState: .nominal, lowPower: false)
            XCTAssertEqual(restored.tacticalMove(nodes: nodes, budget: nominal), defense, "\(nodes) nodes")
        }
    }

    func testUltimateFindsMateAndKeepsSpecialMovesInCaptureSearch() throws {
        var game = ChessGame()
        game.play("f2f3 e7e5 g2g4")
        let before = game
        XCTAssertEqual(game.computerMove(difficulty: .ultimate), move("d8h4"))
        XCTAssertEqual(game, before)
        game.play("d8h4")
        XCTAssertNil(game.computerMove(difficulty: .ultimate))
        var ep = ChessGame()
        ep.play("e2e4 a7a6 e4e5 d7d5")
        XCTAssertTrue(ep.current.moves(capturesOnly: true).contains(move("e5d6")))
        let promotion = position("7k/P7/8/8/8/8/8/7K w - - 0 1")
        XCTAssertEqual(promotion.moves(capturesOnly: true).count, 4)
    }

    func testCheckmateReplayUndoAndRematch() throws {
        var game = ChessGame()
        game.play("f2f3 e7e5 g2g4 d8h4")
        let result = try game.restored()
        XCTAssertEqual(game, result)
        XCTAssertEqual(game.outcome, .won(.black))
        XCTAssertEqual(game.checkedSide, .white)
        XCTAssertEqual(game.finish, .checkmate)
        XCTAssertNil(game.turn)
        XCTAssertNil(game.computerMove())
        XCTAssertTrue(game.legalMoves.isEmpty)
        XCTAssertFalse(game.play(move("a2a3"), by: .white))
        XCTAssertFalse(game.resign(.white))
        XCTAssertFalse(game.agreeDraw())
        XCTAssertEqual(game.replay(through: -1), ChessGame())
        XCTAssertEqual(game.replay(through: .max), result)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game, result.replay(through: 3))
        XCTAssertEqual(game.turn, .black)
        game.play("d8h4")
        XCTAssertTrue(game.rematch())
        XCTAssertEqual(game.whiteSeat, 1)
        XCTAssertEqual(game.turn, .white)
        XCTAssertEqual(game.moves, [])
        XCTAssertNil(game.finish)
        XCTAssertEqual(try game.restored(), game)
        game.play("e2e4")
        XCTAssertTrue(game.resign(.black))
        XCTAssertTrue(game.rematch())
        XCTAssertEqual(game, ChessGame())
    }

    func testStalemateAndMaterial() {
        let stalemate = ChessGame(start: position("7k/5K2/6Q1/8/8/8/8/8 b - -"))
        XCTAssertEqual(stalemate.finish, .stalemate)
        XCTAssertFalse(stalemate.inCheck)
        XCTAssertEqual(stalemate.outcome, .draw)
        for rank in ["8", "1B6", "1N6", "1B1b1B2"] {
            let game = ChessGame(start: position("7k/8/8/8/8/8/\(rank)/K7 w - -"))
            XCTAssertEqual(game.finish, .insufficientMaterial)
            XCTAssertEqual(game.outcome, .draw)
        }
        for rank in ["1NN5", "1Bb5", "1BN5", "1N1n4", "1P6"] {
            let game = ChessGame(start: position("7k/8/8/8/8/8/\(rank)/K7 w - -"))
            XCTAssertEqual(game.outcome, .playing)
        }
    }

    func testThirdOccurrenceSurvivesSaveAndUndoWithUnusedEnPassantSquare() throws {
        var game = ChessGame()
        game.play("a2a4 g8f6 g1f3 f6g8 f3g1")
        XCTAssertEqual(game.outcome, .playing)
        game = try game.restored()
        game.play("g8f6 g1f3 f6g8")
        XCTAssertEqual(game.outcome, .playing)
        game.play("f3g1")
        XCTAssertEqual(game.finish, .repetition)
        XCTAssertEqual(game.outcome, .draw)
        game = try game.restored()
        XCTAssertTrue(game.undo())
        XCTAssertNil(game.finish)
        game.play("f3g5")
        XCTAssertEqual(game.outcome, .playing)
    }

    func testFiftyMoveClockResetAndMatePriority() {
        let before = ChessGame(start: position("7k/8/8/8/8/2n5/5P2/K1R5 w - - 99 60"))
        var game = before
        game.play("c1c3")
        XCTAssertEqual(game.halfmoveClock, 0)
        XCTAssertEqual(game.outcome, .playing)
        game = before
        game.play("f2f3")
        XCTAssertEqual(game.halfmoveClock, 0)
        game = before
        game.play("c1d1")
        XCTAssertEqual(game.finish, .fiftyMove)
        XCTAssertEqual(game.outcome, .draw)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game, before)

        game = ChessGame(start: position("7k/5K2/8/6Q1/8/8/8/8 w - - 99 60"))
        game.play("g5g7")
        XCTAssertEqual(game.finish, .checkmate)
    }

    func testOffBoardResultsAreIndependentActions() throws {
        var game = ChessGame()
        game.play("e2e4 e7e5")
        let original = game
        XCTAssertTrue(game.resign(.white))
        XCTAssertEqual(game.finish, .resignation)
        XCTAssertEqual(game.winner, .black)
        XCTAssertEqual(try game.restored(), game)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game, original)
        XCTAssertTrue(game.agreeDraw())
        XCTAssertEqual(game.finish, .agreedDraw)
        XCTAssertEqual(try game.restored(), game)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game, original)
    }

    func testRejectInvalidSeatMoveAndConflictingResults() throws {
        func reject(_ text: String) {
            XCTAssertThrowsError(try JSONDecoder().decode(ChessGame.self, from: Data(text.utf8)))
        }
        reject(#"{"whiteSeat":-1,"moves":[]}"#)
        reject(#"{"whiteSeat":0,"moves":[],"agreedDraw":true,"resignedBy":"black"}"#)
        reject(#"{"whiteSeat":0,"moves":[{"from":{"row":1,"column":0},"to":{"row":3,"column":0}}]}"#)
        var game = ChessGame()
        game.play("f2f3 e7e5 g2g4 d8h4")
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(game)) as? [String: Any])
        payload["agreedDraw"] = true
        XCTAssertThrowsError(try JSONDecoder().decode(ChessGame.self, from: JSONSerialization.data(withJSONObject: payload)))
        payload.removeValue(forKey: "agreedDraw")
        payload["moves"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(game.moves + [move("a2a3")]))
        XCTAssertThrowsError(try JSONDecoder().decode(ChessGame.self, from: JSONSerialization.data(withJSONObject: payload)))
    }

    func testComputerFindsMateAndLeavesPositionUnchangedAtEveryLevel() {
        var game = ChessGame()
        game.play("f2f3 e7e5 g2g4")
        let start = game
        for difficulty in ChessDifficulty.allCases {
            XCTAssertEqual(game.computerMove(difficulty: difficulty), move("d8h4"))
            XCTAssertEqual(game, start)
        }
    }

    func testCompleteComputerGameCanResumeReplayAndSwapColors() throws {
        var game = ChessGame()
        for _ in 0..<500 {
            guard let turn = game.turn else { break }
            let choice = try XCTUnwrap(game.computerMove(difficulty: .easy))
            XCTAssertTrue(game.play(choice, by: turn))
            if game.moves.count == 9 { game = try game.restored() }
        }
        XCTAssertNotNil(game.finish)
        let saved = try game.restored()
        XCTAssertEqual(saved, game)
        var replay = saved.replay(through: saved.moves.count - 1)
        let last = try XCTUnwrap(saved.lastMove)
        let side = try XCTUnwrap(replay.turn)
        XCTAssertTrue(replay.play(last, by: side))
        XCTAssertEqual(replay, saved)
        XCTAssertTrue(game.rematch())
        XCTAssertEqual(game.whiteSeat, 1)
    }

    func testMediumTakesAnExposedPawnBeforeBringingOutTheQueen() {
        var game = ChessGame()
        game.play("d2d3 e7e5 e2e3 b7b5 c2c4 d7d6")
        // Qf3 threatens the rook on a8, but ...c6 blocks the diagonal and defends b5.
        XCTAssertEqual(game.computerMove(difficulty: .medium), move("c4b5"))
    }

    func testTacticalSearchDefendsKnightAgainstFourthPlyRecapture() throws {
        var game = ChessGame()
        game.play("g1f3 b7b5 b2b3 b8c6 b1c3 e7e6 c3b5 a7a6 b5d4 d8f6")
        // After a4 Nxd4 Nxd4 Qxd4 Black wins a knight. White can defend
        // d4 with c3 or Bb2, or exchange the attacking knight immediately.
        let start = game
        XCTAssertEqual(game.computerMove(difficulty: .medium), move("a2a4"))
        let critical = PracticeBudget(thermalState: .critical, lowPower: false)
        for choice in [game.tacticalMove(nodes: 1_100, budget: critical),
                       game.computerMove(difficulty: .hard),
                       game.computerMove(difficulty: .expert)] {
            var line = start
            let defense = try XCTUnwrap(choice)
            XCTAssertEqual(game, start)
            XCTAssertTrue(line.play(defense, by: .white))
            if defense == move("d4c6") {
                XCTAssertEqual(start.piece(at: square("c6"))?.kind, .knight)
                line.play("d7c6")
                XCTAssertEqual(line.piece(at: square("c6"))?.kind, .pawn)
            } else {
                XCTAssertEqual(line.piece(at: square("d4"))?.kind, .knight)
                line.play("c6d4 f3d4 f6d4")
                XCTAssertTrue(line.legalMoves.contains { $0.to == square("d4") })
            }
        }
    }

    func testEasyRisksARookOnlyWithAnExistingMaterialLead() {
        // The a7 pawn is guarded. An extra rook puts White four pawns ahead.
        let even = ChessGame(start: position("r6k/p7/8/8/8/8/8/R5K1 w - -"))
        let ahead = ChessGame(start: position("r6k/p7/8/8/8/8/8/RR4K1 w - -"))
        let capture = move("a1a7")
        XCTAssertNotEqual(even.computerMove(difficulty: .easy), capture)
        XCTAssertEqual(ahead.computerMove(difficulty: .easy), capture)
        XCTAssertNotEqual(ahead.computerMove(), capture)
    }

    func testComputerLooksAheadToAvoidLosingTheQueen() {
        let game = ChessGame(start: position("r6k/p7/8/8/8/8/8/Q5K1 w - -"))
        let trap = move("a1a7")
        for difficulty in ChessDifficulty.allCases {
            let reply = game.computerMove(difficulty: difficulty)
            XCTAssertNotEqual(reply, trap)
            XCTAssertTrue(game.legalMoves.contains(where: { $0 == reply }))
        }
    }
}
