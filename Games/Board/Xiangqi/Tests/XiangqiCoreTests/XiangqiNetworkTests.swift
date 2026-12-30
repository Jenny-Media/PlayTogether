import XCTest
@testable import BoardKit
@_spi(Benchmark) @testable import XiangqiCore

final class XiangqiNetworkTests: XCTestCase {
    func testRejectsUnknownOrTruncatedNetworks() {
        XCTAssertThrowsError(try XiangqiNetwork(data: Data(count: 108)))
        XCTAssertThrowsError(try XiangqiNetwork(data: Data(count: 11_261_932)))
    }

    private func position(_ history: String) throws -> XiangqiGame {
        var game = XiangqiGame()
        for move in history.split(whereSeparator: \.isWhitespace) {
            let d = move.compactMap(\.wholeNumberValue)
            let action = XiangqiMove(from: .init(row: d[0], column: d[1]), to: .init(row: d[2], column: d[3]))
            let side = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(action, by: side))
        }
        return game
    }

    #if os(macOS) && !DEBUG
    func testUltimateUsesTheNetworkAndRetainsTheClassicalFallback() throws {
        // Opening 28973 separates the new neural limit from both previous searches.
        let game = try position("7775 2726 9170 2125")
        let classical = XiangqiMove(from: .init(row: 7, column: 1), to: .init(row: 7, column: 4))
        let oldNeural = XiangqiMove(from: .init(row: 9, column: 7), to: .init(row: 7, column: 6))
        let neural = XiangqiMove(from: .init(row: 9, column: 7), to: .init(row: 7, column: 8))
        let network = try XCTUnwrap(XiangqiNetwork.shared)
        // Move both time guards out of the way for the exact node-budget
        // checks. A busy host may end the real search one iteration earlier.
        let start = ContinuousClock.now.advanced(by: .seconds(90))
        let budget = PracticeBudget(thermalState: .nominal, lowPower: false, start: start)
        XCTAssertEqual(game.tacticalMove(nodes: 40_000, budget: budget, network: network), oldNeural)
        XCTAssertEqual(game.ultimateMove(network: network, budget: budget, start: start), neural)
        XCTAssertEqual(game.ultimateMove(network: nil, budget: budget, start: start), classical)
        XCTAssertEqual(game.tacticalMove(nodes: 40_000, budget: budget, network: nil), classical)
    }

    func testTimedUltimateReturnsLegalMovesWithAndWithoutWeights() throws {
        let game = try position("7775 2726 9170 2125")
        let choices = [game.computerMove(difficulty: .ultimate),
                       game.computerMove(difficulty: .ultimate, network: nil),
                       game.benchmarkClassicalUltimateMove()]
        for choice in choices {
            XCTAssertTrue(game.legalMoves.contains(try XCTUnwrap(choice)))
        }
    }

    func testExpertSearchesPastTheFormerBudget() throws {
        // The extra completed iteration changes the developing move on this opening.
        let game = try position("7173 2122 6252 2724")
        let network = try XCTUnwrap(XiangqiNetwork.shared)
        let former = XiangqiMove(from: .init(row: 9, column: 7), to: .init(row: 7, column: 6))
        let deeper = XiangqiMove(from: .init(row: 9, column: 2), to: .init(row: 7, column: 4))
        XCTAssertEqual(XiangqiGame.expertNodes, 18_000)
        XCTAssertEqual(game.tacticalMove(nodes: 11_000, network: network), former)
        XCTAssertEqual(game.computerMove(difficulty: .expert), deeper)
        XCTAssertEqual(game.computerMove(difficulty: .expert, network: nil), game.tacticalMove(nodes: 5_500))
    }

    func testNeuralMiddleLevelsMakeDistinctDecisionsAndKeepTheirFallbacks() throws {
        // Full-budget decisions from the same middlegame. All three neural
        // choices differ from one another and from the previous policies.
        let game = try position("""
            7776 2724 6656 2123 7174 2464 9584 0728 9172 6444 9778 0122
            9091 2324 9131 3242 3132 0020 9897 3848 7464 2414 9727 0224
            """)
        let network = try XCTUnwrap(XiangqiNetwork.shared)
        let medium = XiangqiMove(from: .init(row: 2, column: 7), to: .init(row: 2, column: 5))
        let hard = XiangqiMove(from: .init(row: 5, column: 6), to: .init(row: 4, column: 6))
        let expert = XiangqiMove(from: .init(row: 2, column: 7), to: .init(row: 1, column: 7))
        let easy = XiangqiMove(from: .init(row: 7, column: 6), to: .init(row: 3, column: 6))
        XCTAssertEqual(game.computerMove(difficulty: .easy), easy)
        XCTAssertEqual(game.computerMove(difficulty: .easy, network: network), easy)
        XCTAssertEqual(game.computerMove(difficulty: .medium), medium)
        XCTAssertEqual(game.computerMove(difficulty: .hard), hard)
        XCTAssertEqual(game.computerMove(difficulty: .expert), expert)
        XCTAssertEqual(game.computerMove(difficulty: .medium, network: nil), easy)
        XCTAssertEqual(game.computerMove(difficulty: .hard, network: nil), game.tacticalMove(nodes: 1_100))
        XCTAssertEqual(game.computerMove(difficulty: .expert, network: nil), game.tacticalMove(nodes: 5_500))
    }
    #endif

    func testCC0ReferenceEvaluations() throws {
        let model = try XCTUnwrap(XiangqiNetwork.shared)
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
        XCTAssertEqual(game.computerMove(difficulty: .ultimate), XiangqiMove(from: .init(row: 9, column: 4), to: .init(row: 8, column: 4)))
        let mate = try position("9080 2124 6656 2464 5646 2757 4636 5754")
        XCTAssertNil(mate.computerMove(difficulty: .ultimate))
    }
}
