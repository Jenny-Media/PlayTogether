@testable import BoardKit
import XCTest
@testable import XiangqiCore

private func point(_ row: Int, _ col: Int) -> XiangqiPoint {
    XiangqiPoint(row: row, column: col)
}

private func move(_ row: Int, _ col: Int, _ newRow: Int, _ newCol: Int) -> XiangqiMove {
    XiangqiMove(from: point(row, col), to: point(newRow, newCol))
}

private func red(_ kind: XiangqiKind) -> XiangqiPiece {
    XiangqiPiece(side: .red, kind: kind)
}

private func black(_ kind: XiangqiKind) -> XiangqiPiece {
    XiangqiPiece(side: .black, kind: kind)
}

private func position(_ pieces: [XiangqiPoint: XiangqiPiece], turn: XiangqiSide = .red) -> XiangqiGame {
    var board = [point(9, 4): red(.general), point(0, 4): black(.general), point(5, 4): red(.soldier)]
    board.merge(pieces) { _, occupant in occupant }
    return XiangqiGame(start: XiangqiPosition(pieces: board, side: turn))
}

private func repeatCycle(_ moves: [XiangqiMove], from start: XiangqiGame) throws -> XiangqiGame {
    var game = start
    for _ in 0..<2 {
        for move in moves {
            let turn = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(move, by: turn), "\(move)")
        }
    }
    return game
}

final class XiangqiNotationTests: XCTestCase {
    func testFileEdgesFromBothSeats() {
        let columns = Array(0..<9)
        XCTAssertEqual(columns.map(XiangqiSide.red.fileLabel).joined(), "九八七六五四三二一")
        XCTAssertEqual(columns.map(XiangqiSide.black.fileLabel).joined(), "123456789")
        XCTAssertEqual(columns.reversed().map(XiangqiSide.red.fileLabel).joined(), "一二三四五六七八九")
        XCTAssertEqual(columns.reversed().map(XiangqiSide.black.fileLabel).joined(), "987654321")
    }

    func testHistoryUsesPositionBeforeEachMove() throws {
        var game = XiangqiGame()
        XCTAssertNil(game.notation(at: -1))
        XCTAssertNil(game.notation(at: 0))
        for action in [move(7, 7, 7, 4), move(0, 7, 2, 6), move(7, 4, 3, 4)] {
            XCTAssertTrue(game.play(action, by: try XCTUnwrap(game.turn)))
        }
        XCTAssertEqual(game.notation(at: 0)?.chinese(), "炮二平五")
        XCTAssertEqual(game.notation(at: 0)?.international, "C2.5")
        XCTAssertEqual(game.notation(at: 1)?.chinese(), "马8进7")
        XCTAssertEqual(game.notation(at: 1)?.international, "H8+7")
        XCTAssertEqual(game.notation(at: 2)?.chinese(), "炮五进四")
        let restored = try JSONDecoder().decode(XiangqiGame.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(restored.notation(at: 0)?.chinese(), "炮二平五")
        let replay = restored.replay(through: 2)
        XCTAssertEqual(replay.notation(at: 1)?.chinese(traditional: true), "馬8進7")
        XCTAssertNil(replay.notation(at: 2))
        XCTAssertTrue(game.undo())
        XCTAssertTrue(game.play(move(6, 4, 5, 4), by: .red))
        XCTAssertEqual(game.notation(at: 2)?.chinese(), "兵五进一")
    }

    func testStackedPiecesAndDiagonalDestinations() {
        let board = XiangqiPosition(pieces: [
            point(1, 3): black(.chariot), point(6, 3): black(.chariot),
            point(9, 2): red(.elephant), point(5, 2): red(.elephant),
            point(6, 7): red(.cannon), point(4, 7): red(.cannon)
        ], side: .red)
        func record(_ action: XiangqiMove) -> XiangqiNotation? {
            XiangqiNotation(move: action, position: board)
        }
        XCTAssertEqual(record(move(1, 3, 0, 3))?.chinese(traditional: true), "後車退1")
        XCTAssertEqual(record(move(6, 3, 6, 6))?.chinese(), "前车平7")
        XCTAssertEqual(record(move(9, 2, 7, 4))?.chinese(), "相七进五")
        XCTAssertEqual(record(move(4, 7, 5, 7))?.international, "C+-1")
        XCTAssertEqual(record(move(6, 7, 6, 6))?.chinese(), "后炮平三")
    }

    func testSoldiersInOneOrSeveralStacks() {
        var pieces = [point(1, 5): red(.soldier), point(3, 5): red(.soldier), point(4, 5): red(.soldier)]
        func notation(_ row: Int, _ column: Int) -> XiangqiNotation? {
            XiangqiNotation(move: move(row, column, row, 4), position: .init(pieces: pieces, side: .red))
        }
        XCTAssertEqual(notation(3, 5)?.chinese(), "中兵平五")
        pieces[point(2, 5)] = red(.soldier)
        XCTAssertEqual(notation(3, 5)?.chinese(), "三兵平五")
        pieces[point(2, 5)] = nil
        pieces[point(2, 3)] = red(.soldier)
        XCTAssertEqual(notation(2, 3)?.chinese(), "兵六平五")
        pieces[point(4, 3)] = red(.soldier)
        XCTAssertEqual(notation(2, 3)?.chinese(), "四兵平五")
        XCTAssertEqual(notation(4, 3)?.international, "Pe.5")
    }
}

final class XiangqiGameTests: XCTestCase {
    // The explicit node limits in these tests already account for throttling.
    private var nominal: PracticeBudget { PracticeBudget(thermalState: .nominal, lowPower: false) }

    private func tacticalPosition(continuation: String) throws -> XiangqiGame {
        // Each move encodes source row, column, destination row, column.
        // Keep the entire history for check, chase and repetition decisions.
        let history = """
        7151 0314 7772 2724 6858 0122 5131 2464 9484 0220 6252 0728 8483 1423 8373 0818
        3181 0414 9274 0624 6050 3040 7270 6460 8187 2446 7456 2141 9183 1815 5242 4181
        9674 6062 8727 0004 2725 2230 9888 1517 7080 3242 9584 1777 8371 6272 8495 8187
        2535 1424 5848 7717 7152 4252 3538 0401 8887 0161 8081 3022 4847 2807 3837 2230
        8184 2002 9785 3444 5678 2414 6656 6160 8577 0224 7383 3022 3738 2243 8373 4454
        9091 6066 3808 7262 9181 1727 8161 4355 6131 6263 \(continuation)
        """
        return try restoredPosition(history)
    }

    private func restoredPosition(_ history: String) throws -> XiangqiGame {
        var game = XiangqiGame()
        for token in history.split(whereSeparator: \.isWhitespace) {
            let p = token.compactMap(\.wholeNumberValue)
            let side = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(move(p[0], p[1], p[2], p[3]), by: side))
        }
        return try JSONDecoder().decode(XiangqiGame.self, from: JSONEncoder().encode(game))
    }

    func testOnlyDefenseSurvivesLimitedSearch() throws {
        // Each line has one legal defense. Play out the previously selected
        // move and the mating reply to keep the threat explicit.
        let positions = [
            ("9080 2124 6656 2464 5646 2757", "4636 5754", move(9, 4, 8, 4)),
            ("9170 2797 7174 0224 7434 2442 7757", "0010 5754", move(0, 4, 1, 4)),
            ("9674 2161 7776 3646 7456 2787 9274 3242 9080 8767 8090 6764 7496 6151 9484 5155 8494 0010",
             "5678 5554", move(9, 4, 8, 4)),
            // Expert vs Hard, opening seed 12455 with Expert playing Black.
            ("""
            6454 2722 9274 0224 9183 0726 9776 2161 6252 0807 7797 0113 9070 6163 8364 0787 9878 0010
            7173 2252 7072 3242 6050 1332 6656 1014 6858 8783 9384 3444 7262 1411 6263 1191 8493 5292
            9384 9295 8493 9593 6361 9192 6162 9262 7393 6292
            """, "5040 9293", move(6, 4, 7, 2)),
            ("""
            9674 0224 9172 2726 7101 0001 9776 0314 7717 3646 1715 0818 1535 0103 9384 1815 3532 2171
            3238 0383 3830 7174 8493 7473 3033 7375 3332 7585 3212 1403 1232 1575 3212 7576 7291 7674
            9384 4656 6656 0314 5646 2628 9896 1425 9656 2514 5654 0726 4636 3444 5444 8586
            """, "1202 8696", move(4, 4, 4, 6))
        ]
        for (history, trap, defense) in positions {
            XCTAssertEqual(try restoredPosition(history + " " + trap).finish, .checkmate)
            let game = try restoredPosition(history)
            for level in [BoardDifficulty.medium, .hard, .expert, .ultimate] {
                XCTAssertEqual(game.computerMove(difficulty: level), defense, trap)
            }
            // Exercise the effective node limits when power or heat restricts the search.
            let network = try XCTUnwrap(XiangqiNetwork.shared)
            for nodes in [1_900, 4_500, XiangqiGame.expertNodes, XiangqiGame.ultimateNodes] {
                for divisor in [2, 4, 8] {
                    let move = game.tacticalMove(nodes: nodes / divisor, budget: nominal, network: network)
                    XCTAssertEqual(move, defense, "\(trap), \(nodes / divisor) nodes")
                }
            }
            for nodes in [137, 275, 550, 687, 1_100] {
                XCTAssertEqual(game.tacticalMove(nodes: nodes, budget: nominal), defense, "\(trap), \(nodes) nodes")
            }
        }
    }

    func testUltimateBudgetAndExpiredDeadline() throws {
        XCTAssertEqual(XiangqiGame.ultimateNodes, 200_000)
        for (state, lowPower, divisor) in [(ProcessInfo.ThermalState.nominal, false, 1),
                                           (.fair, true, 2), (.serious, false, 4), (.critical, true, 8)] {
            let budget = PracticeBudget(thermalState: state, lowPower: lowPower)
            XCTAssertEqual(XiangqiGame.ultimateTimeLimit(for: budget), .milliseconds(2_800 / divisor))
            XCTAssertEqual(budget.limit(XiangqiGame.ultimateNodes), 200_000 / divisor)
        }

        let game = try restoredPosition("7775 2726 9170 2125")
        let network = try XCTUnwrap(XiangqiNetwork.shared)
        let expired = ContinuousClock.now.advanced(by: .milliseconds(-2_801))
        for model in [network, nil] {
            let choice = game.ultimateMove(network: model, budget: nominal, start: expired)
            XCTAssertEqual(try XCTUnwrap(choice), game.legalMoves.first)
        }
    }

    func testUltimateDefendsAgainstMateBeforeExtendingCaptures() throws {
        let network = try XCTUnwrap(XiangqiNetwork.shared)
        for continuation in ["3101", "3121", "3130"] {
            let game = try tacticalPosition(continuation: continuation)
            XCTAssertEqual(game.turn, .black)
            for nodes in [5_000, 10_000, 20_000, 40_000] {
                var defended = game
                let choice = try XCTUnwrap(game.tacticalMove(nodes: nodes, budget: nominal, network: network))
                XCTAssertTrue(defended.play(choice, by: .black))
                XCTAssertNotEqual(defended.winner, .red)
                for reply in defended.legalMoves {
                    var next = defended
                    XCTAssertTrue(next.play(reply, by: .red))
                    XCTAssertNotEqual(next.winner, .red, "\(continuation), \(nodes) nodes, \(choice), \(reply)")
                }
            }
        }
    }

    func testUltimateKeepsMateWhenTheFirstSearchIterationExceedsTheThermalBudget() throws {
        let game = try tacticalPosition(continuation: "8494 6360 9484 2717 3101 1727 4748")
        XCTAssertEqual(game.moves.count, 97)
        var trap = game
        XCTAssertTrue(trap.play(try XCTUnwrap(game.legalMoves.first), by: .black))
        XCTAssertTrue(trap.play(move(0, 1, 1, 1), by: .red))
        XCTAssertEqual(trap.winner, .red)
        let network = try XCTUnwrap(XiangqiNetwork.shared)
        for nodes in [5_000, 10_000, 40_000] {
            var next = game
            let win = try XCTUnwrap(game.tacticalMove(nodes: nodes, budget: nominal, network: network))
            XCTAssertEqual(win, move(6, 6, 6, 3))
            XCTAssertTrue(next.play(win, by: .black))
            XCTAssertEqual(next.finish, .checkmate)
            XCTAssertEqual(next.winner, .black)
        }
    }

    func testUltimateWinsAndGeometricFilterPreservesAllLegalMoves() throws {
        var game = position([point(1, 0): red(.chariot), point(2, 1): red(.chariot)])
        let start = game
        let best = try XCTUnwrap(game.computerMove(difficulty: .ultimate))
        XCTAssertEqual(game, start)
        XCTAssertTrue(game.play(best, by: .red))
        XCTAssertEqual(game.winner, .red)
        XCTAssertNil(game.computerMove(difficulty: .ultimate))

        game = XiangqiGame()
        for i in 0..<32 {
            guard let turn = game.turn else { break }
            var all = [XiangqiMove]()
            for a in 0..<90 {
                for b in 0..<90 {
                    let candidate = move(a / 9, a % 9, b / 9, b % 9)
                    if game.current.after(candidate) != nil { all.append(candidate) }
                }
            }
            XCTAssertEqual(game.legalMoves, all)
            XCTAssertEqual(game.current.moves(capturesOnly: true), all.filter { game.piece(at: $0.to) != nil })
            XCTAssertTrue(game.play(all[(i * 13 + 5) % all.count], by: turn))
        }
    }

    func testEasyAvoidsTradingAChariotForAGuardedSoldier() {
        let game = position([point(7, 0): red(.chariot), point(3, 0): black(.soldier), point(0, 0): black(.chariot)])
        let trap = move(7, 0, 3, 0)
        XCTAssertTrue(game.legalMoves.contains(trap))
        XCTAssertNotNil(game.computerMove(difficulty: .easy))
        XCTAssertNotEqual(game.computerMove(difficulty: .easy), trap)
    }

    func testMediumAndTacticalSearchAvoidLosingByRepeatedCheck() throws {
        var game = XiangqiGame()
        // The final six plies repeat the same check and evasion. Red has
        // a material gain on the board after the next cycle, but no turn.
        let moves = ["9080", "0314", "8083", "1425", "6454", "2151", "7175", "0120",
                     "6858", "2012", "8323", "1233", "9270", "2747", "2324", "0403",
                     "2423", "0304", "2324", "0403"]
        for code in moves {
            let p = code.compactMap(\.wholeNumberValue)
            XCTAssertTrue(game.play(move(p[0], p[1], p[2], p[3]), by: try XCTUnwrap(game.turn)))
        }
        let restored = try JSONDecoder().decode(XiangqiGame.self, from: JSONEncoder().encode(game))
        let check = move(2, 4, 2, 3)
        XCTAssertTrue(game.play(check, by: .red))
        XCTAssertEqual(game.legalMoves, [move(0, 3, 0, 4)])
        XCTAssertTrue(game.play(move(0, 3, 0, 4), by: .black))
        XCTAssertEqual(game.finish, .repeatedCheck)
        XCTAssertEqual(game.winner, .black)
        for level in [BoardDifficulty.medium, .hard, .expert] {
            XCTAssertNotEqual(try XCTUnwrap(restored.computerMove(difficulty: level)), check)
        }
    }

    func testTacticalSearchPrefersACheckingForkToTakingASoldier() {
        var game = position([point(4, 2): red(.horse), point(3, 5): black(.chariot),
                             point(6, 3): black(.soldier)])
        let fork = move(4, 2, 2, 3)
        let start = game
        XCTAssertEqual(game.computerMove(difficulty: .medium, network: nil), move(4, 2, 6, 3))
        XCTAssertEqual(game.computerMove(difficulty: .medium), fork)
        XCTAssertEqual(game.computerMove(difficulty: .hard), fork)
        XCTAssertEqual(game.computerMove(difficulty: .expert), fork)
        XCTAssertEqual(game, start)
        XCTAssertTrue(game.play(fork, by: .red))
        XCTAssertTrue(game.inCheck)
        XCTAssertFalse(game.legalMoves.isEmpty)
        for escape in game.legalMoves {
            var line = game
            XCTAssertTrue(line.play(escape, by: .black))
            XCTAssertTrue(line.play(move(2, 3, 3, 5), by: .red))
            XCTAssertFalse(line.legalMoves.contains { $0.to == point(3, 5) })
        }
    }

    func testOpeningAndRejectedMovesLeaveNoTrace() {
        var game = XiangqiGame()
        let opening = game
        XCTAssertEqual(game.turn, .red)
        XCTAssertEqual(game.redSeat, 0)
        XCTAssertEqual(game.legalMoves.count, 44)
        XCTAssertEqual(game.piece(at: point(0, 3)), black(.advisor))
        XCTAssertEqual(game.piece(at: point(9, 4)), red(.general))
        XCTAssertTrue(game.legalMoves(from: point(0, 1)).isEmpty)
        XCTAssertFalse(game.play(move(6, 0, 5, 0), by: .black))
        for invalid in [
            move(3, 0, 4, 0), move(9, 0, 6, 0), move(9, 0, 9, 0), move(9, 0, 8, 1),
            move(9, 0, .max, 0), move(.min, 0, 1, 0), move(9, 0, 9, -1),
        ] {
            XCTAssertFalse(game.play(invalid, by: .red))
        }
        XCTAssertFalse(game.undo())
        XCTAssertFalse(game.rematch())
        XCTAssertEqual(game, opening)
    }

    func testPalaceAndFacingGenerals() {
        let game = XiangqiGame(start: XiangqiPosition(pieces: [
            point(7, 4): red(.general), point(7, 3): red(.advisor), point(0, 3): black(.general),
        ], side: .red))
        XCTAssertEqual(Set(game.legalMoves(from: point(7, 4)).map(\.to)), [point(7, 5), point(8, 4)])
        XCTAssertEqual(game.legalMoves(from: point(7, 3)), [move(7, 3, 8, 4)])

        var pin = position([point(5, 4): red(.chariot)])
        XCTAssertFalse(pin.play(move(5, 4, 5, 3), by: .red))
        XCTAssertFalse(pin.play(move(5, 4, 0, 4), by: .red))
        XCTAssertTrue(pin.play(move(5, 4, 3, 4), by: .red))
        XCTAssertEqual(pin.checkedSide, .black)
        XCTAssertFalse(pin.play(move(0, 4, 1, 4), by: .black))
        XCTAssertTrue(pin.play(move(0, 4, 0, 3), by: .black))
        XCTAssertNil(pin.checkedSide)
    }

    func testHorseLegElephantEyeAndRiver() {
        let game = position([
            point(5, 2): red(.horse), point(4, 2): black(.soldier),
            point(9, 2): red(.elephant), point(8, 1): red(.soldier),
        ])
        let horse = game.legalMoves(from: point(5, 2)).map(\.to)
        XCTAssertFalse(horse.contains(point(3, 1)))
        XCTAssertFalse(horse.contains(point(3, 3)))
        XCTAssertTrue(horse.contains(point(4, 0)))
        XCTAssertEqual(game.legalMoves(from: point(9, 2)), [move(9, 2, 7, 4)])

        let elephant = position([point(5, 2): red(.elephant)])
        XCTAssertEqual(Set(elephant.legalMoves(from: point(5, 2)).map(\.to)), [point(7, 0), point(7, 4)])
    }

    func testSoldiersAdvanceAndThenMayMoveSideways() {
        let game = position([point(4, 0): red(.soldier)])
        XCTAssertEqual(game.legalMoves(from: point(5, 4)), [move(5, 4, 4, 4)])
        XCTAssertEqual(Set(game.legalMoves(from: point(4, 0)).map(\.to)), [point(3, 0), point(4, 1)])
        let mirror = position([point(5, 8): black(.soldier), point(4, 0): black(.soldier)], turn: .black)
        XCTAssertEqual(mirror.legalMoves(from: point(4, 0)), [move(4, 0, 5, 0)])
        XCTAssertEqual(Set(mirror.legalMoves(from: point(5, 8)).map(\.to)), [point(6, 8), point(5, 7)])
    }

    func testChariotsCannotJumpAndCannonsNeedExactlyOneScreenToCapture() {
        var game = XiangqiGame()
        XCTAssertFalse(game.play(move(9, 0, 5, 0), by: .red))
        XCTAssertFalse(game.play(move(7, 1, 2, 1), by: .red))
        XCTAssertFalse(game.play(move(7, 1, 1, 1), by: .red))
        XCTAssertTrue(game.play(move(7, 1, 0, 1), by: .red))
        XCTAssertEqual(game.piece(at: point(0, 1)), red(.cannon))

        var double = position([
            point(7, 1): red(.cannon), point(4, 1): black(.horse),
            point(3, 1): red(.soldier), point(0, 1): black(.horse),
        ])
        XCTAssertFalse(double.play(move(7, 1, 0, 1), by: .red))
        XCTAssertTrue(double.play(move(7, 1, 5, 1), by: .red))
    }

    func testAddingAScreenWouldExposeTheGeneral() {
        var game = position([
            point(2, 4): black(.cannon), point(7, 0): red(.chariot),
            point(6, 8): red(.soldier),
        ])
        XCTAssertTrue(game.inCheck)
        XCTAssertFalse(game.play(move(6, 8, 5, 8), by: .red))
        XCTAssertTrue(game.play(move(7, 0, 7, 4), by: .red))
        XCTAssertFalse(game.inCheck)
    }

    func testHardDefendsMateEvenWhenAnotherCaptureCostsMore() throws {
        let game = XiangqiGame(start: XiangqiPosition(pieces: [
            point(0, 4): black(.general), point(0, 3): black(.advisor), point(2, 1): black(.horse),
            point(0, 0): black(.chariot), point(5, 8): black(.chariot),
            point(9, 5): red(.general), point(0, 1): red(.soldier), point(1, 3): red(.soldier),
            point(0, 2): red(.chariot), point(7, 8): red(.chariot),
        ], side: .black))
        // Taking the chariot exposes a chariot and a cheaper advisor. Only
        // taking the advisor mates, so material alone cannot rule it out.
        var trap = game
        XCTAssertTrue(trap.play(move(5, 8, 7, 8), by: .black))
        XCTAssertTrue(trap.legalMoves.contains(move(0, 1, 0, 0)))
        XCTAssertTrue(trap.play(move(0, 2, 0, 3), by: .red))
        XCTAssertEqual(trap.finish, .checkmate)

        var defended = game
        let choice = try XCTUnwrap(game.computerMove(difficulty: .hard))
        XCTAssertTrue(defended.play(choice, by: .black))
        for reply in defended.legalMoves {
            var next = defended
            XCTAssertTrue(next.play(reply, by: .red))
            XCTAssertNotEqual(next.winner, .red, "Lost immediately to \(reply)")
        }
    }

    func testComputerTakesImmediateWinAndCheckmateEndsPlay() throws {
        var game = position([point(1, 0): red(.chariot), point(2, 1): red(.chariot)])
        var computer = game
        let best = try XCTUnwrap(computer.computerMove())
        XCTAssertEqual(best, computer.computerMove())
        XCTAssertTrue(computer.play(best, by: .red))
        XCTAssertEqual(computer.winner, .red)

        XCTAssertTrue(game.play(move(2, 1, 0, 1), by: .red))
        XCTAssertEqual(game.finish, .checkmate)
        XCTAssertEqual(game.checkedSide, .black)
        XCTAssertEqual(game.outcome, .won(.red))
        XCTAssertNil(game.turn)
        XCTAssertNil(game.computerMove())
        XCTAssertTrue(game.legalMoves.isEmpty)
        XCTAssertFalse(game.resign(.black))
        XCTAssertFalse(game.agreeDraw())
        XCTAssertTrue(game.undo())
        XCTAssertNil(game.finish)
        XCTAssertEqual(game.turn, .red)
    }

    func testStalematedSideLoses() {
        var game = XiangqiGame(start: XiangqiPosition(pieces: [
            point(9, 4): red(.general), point(0, 3): black(.general), point(2, 0): red(.chariot),
        ], side: .red))
        XCTAssertTrue(game.play(move(2, 0, 1, 0), by: .red))
        XCTAssertFalse(game.inCheck)
        XCTAssertEqual(game.winner, .red)
        XCTAssertEqual(game.finish, .stalemate)
    }

    func testPerpetualCheckLosesAtThirdOccurrence() throws {
        var game = try repeatCycle([
            move(1, 3, 1, 4), move(0, 4, 0, 3), move(1, 4, 1, 3), move(0, 3, 0, 4),
        ], from: position([point(1, 3): red(.chariot)]))
        XCTAssertEqual(game.finish, .repeatedCheck)
        XCTAssertEqual(game.winner, .black)
        XCTAssertEqual(game.moves.count, 8)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.checkedSide, .black)
        XCTAssertEqual(game.outcome, .playing)
        XCTAssertTrue(game.play(move(0, 3, 0, 4), by: .black))
        XCTAssertEqual(game.finish, .repeatedCheck)
    }

    func testPerpetualChaseFollowsTheSameMovingHorse() throws {
        let game = try repeatCycle([
            move(6, 0, 6, 2), move(3, 2, 4, 0), move(6, 2, 6, 0), move(4, 0, 3, 2),
        ], from: position([point(6, 0): red(.chariot), point(3, 2): black(.horse)]))
        XCTAssertEqual(game.finish, .repeatedChase)
        XCTAssertEqual(game.winner, .black)
    }

    func testThreatsToDifferentHorsesAreNotPerpetualChase() throws {
        let game = try repeatCycle([
            move(6, 0, 6, 2), move(0, 4, 0, 3), move(6, 2, 6, 0), move(0, 3, 0, 4),
        ], from: position([
            point(6, 0): red(.chariot), point(3, 2): black(.horse), point(3, 0): black(.horse),
        ]))
        XCTAssertEqual(game.finish, .repetition)
        XCTAssertEqual(game.outcome, .draw)
    }

    func testQuietDrawAfterSixtyRoundsWithoutACapture() {
        let reds = [
            point(7, 8), point(7, 7), point(7, 6), point(7, 5),
            point(6, 5), point(6, 6), point(6, 7), point(6, 8),
        ]
        let blacks = [
            point(2, 0), point(2, 1), point(2, 2), point(3, 2), point(3, 1), point(3, 0), point(1, 0),
        ]
        var game = position([reds[0]: red(.chariot), blacks[0]: black(.chariot)])
        for i in 0..<60 {
            for side in [XiangqiSide.red, .black] {
                let path = side == .red ? reds : blacks
                let action = XiangqiMove(from: path[i % path.count], to: path[(i + 1) % path.count])
                XCTAssertTrue(game.play(action, by: side))
            }
        }
        XCTAssertEqual(game.finish, .noCapture)
        XCTAssertEqual(game.outcome, .draw)
    }

    func testSavedPositionRetainsRepetitionAndReplayIsIndependent() throws {
        let cycle = [
            move(9, 1, 7, 2), move(0, 1, 2, 2), move(7, 2, 9, 1), move(2, 2, 0, 1),
        ]
        let game = try repeatCycle(cycle, from: XiangqiGame())
        XCTAssertEqual(game.finish, .repetition)
        XCTAssertEqual(game.replay(through: -1), XiangqiGame())
        XCTAssertEqual(game.replay(through: 99), game)
        var resumed = try roundTrip(game.replay(through: 7))
        XCTAssertEqual(resumed.turn, .black)
        XCTAssertTrue(resumed.play(cycle[3], by: .black))
        XCTAssertEqual(resumed, game)
        XCTAssertEqual(try roundTrip(game), game)
    }

    func testCaptureUndoDrawResignationAndSeatRotation() throws {
        var game = XiangqiGame()
        XCTAssertTrue(game.play(move(7, 1, 0, 1), by: .red))
        XCTAssertTrue(game.play(move(0, 0, 0, 1), by: .black))
        XCTAssertEqual(try roundTrip(game), game)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.piece(at: point(0, 1)), red(.cannon))
        XCTAssertEqual(game.piece(at: point(0, 0)), black(.chariot))
        let active = game
        XCTAssertTrue(game.agreeDraw())
        XCTAssertEqual(game.finish, .agreedDraw)
        XCTAssertEqual(try roundTrip(game), game)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game, active)
        XCTAssertTrue(game.resign(.red))
        XCTAssertEqual(game.winner, .black)
        XCTAssertEqual(try roundTrip(game), game)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game, active)
        XCTAssertTrue(game.resign(.black))
        XCTAssertTrue(game.rematch())
        XCTAssertEqual(game.turn, .red)
        XCTAssertEqual(game.redSeat, 1)
        XCTAssertTrue(game.moves.isEmpty)
        XCTAssertEqual(try roundTrip(game), game)
    }

    func testDecodeRejectsInvalidSeatIllegalMoveAndConflictingResults() {
        let invalid = [
            #"{"redSeat":2,"moves":[]}"#,
            #"{"redSeat":0,"moves":[{"from":{"row":0,"column":0},"to":{"row":1,"column":0}}]}"#,
            #"{"redSeat":0,"moves":[],"resignedBy":"red","agreedDraw":true}"#,
        ]
        for sample in invalid {
            XCTAssertThrowsError(try JSONDecoder().decode(XiangqiGame.self, from: Data(sample.utf8)))
        }
    }

    private func roundTrip(_ game: XiangqiGame) throws -> XiangqiGame {
        try JSONDecoder().decode(XiangqiGame.self, from: JSONEncoder().encode(game))
    }
}
