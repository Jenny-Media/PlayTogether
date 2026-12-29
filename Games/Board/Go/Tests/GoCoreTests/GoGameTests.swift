@testable import BoardKit
import Foundation
@testable import GoCore
import XCTest

final class GoGameTests: XCTestCase {
    func testPolicyCannotRestartAnUnsupportedEndgameInvasion() throws {
        // White to play after 83 plays. The network favors a legal invasion
        // at 79, but it takes nothing and has no friendly neighbor.
        let game = try restored(position([
            13, 20, 31, 47, 56, 48, 57, 21, 22, 19, 30, 29, 39, 49, 38, 37, 58, 10, 40, 50,
            59, 12, 41, 51, 60, 1, 42, 52, 61, 18, 24, 3, 43, 4, 23, 5, 14, 6, 15, 7,
            16, 27, 33, 8, 17, 64, 55, 46, 65, 53, 62, 44, 69, 35, 34, 26, 66, 25, 68, 54,
            70, 32, 24, 63, 23, 73, 33, 74, 34, 75, 43, 42, 22, 15, 31, 41, 30, 14, 39, 38,
            67, 76, 77
        ]))
        XCTAssertEqual(game.playCount, 83)
        XCTAssertEqual(game.policyMove(minimumPrior: 0.69), .place(79))
        XCTAssertEqual(game.score.territory[79], .black)
        XCTAssertFalse(game.neighbors(79).contains { game.stones[$0] == .white })
        XCTAssertTrue(try XCTUnwrap(game.placement(79, by: .white)).captured.isEmpty)
        for level in [BoardDifficulty.medium, .hard, .expert] {
            XCTAssertEqual(game.computerMove(difficulty: level), .place(40), "\(level)")
        }
    }

    func testMediumRejectsSupportedEndgameMoveInOwnTerritory() throws {
        // 9×9 seed 9978. Black has support and enough liberties at 35,
        // but filling its own territory takes no stones.
        let game = try position([
            34, 70, 20, 47, 56, 24, 23, 60, 61, 33, 69, 51, 71, 59, 79, 30, 42, 21, 50, 29,
            38, 22, 48, 32, 46, 14, 15, 58, 13, 57, 5, 31, 23, 39, 40, 14, 28, 49, 23, 41,
            43, 47, 37, 14, 48, 25, 23, 47, 66, 14, 48, 10, 23, 47, 19, 14, 48, 11, 23, 47,
            12, 14, 48, 16, 23, 47, 52, 14, 48, 6, 68, 4, 67, 3, 26, 47, 1, 64, 48, 55,
            65, 47, 17, 2, 48, 0, 18, 47, 9, 7, 48, 73, 47, 54, 1, 74, 45, 0, 75, 8
        ])
        XCTAssertEqual(game.playCount, 100)
        XCTAssertEqual(game.turn, .black)
        XCTAssertEqual(game.policyMove(minimumPrior: 0.82), .place(35))
        XCTAssertEqual(game.score.territory[35], .black)
        XCTAssertTrue(game.neighbors(35).contains { game.stones[$0] == .black })
        let move = try XCTUnwrap(game.placement(35, by: .black))
        XCTAssertTrue(move.captured.isEmpty)
        let liberties = game.chain(35, on: move.board).boundary.filter { move.board[$0] == nil }
        XCTAssertEqual(liberties.count, 4)
        XCTAssertEqual(game.computerMove(difficulty: .medium), .place(1))
    }

    func testHardRejectsSupportedEndgameMoveWithOneLiberty() throws {
        // 9×9 seed 9993. White can extend into neutral space at 0,
        // but the joined chain would have just one liberty.
        let game = try position([
            11, 57, 59, 24, 56, 47, 48, 39, 49, 55, 65, 40, 38, 46, 58, 29, 66, 37, 30, 31,
            21, 22, 23, 20, 12, 32, 14, 13, 33, 42, 34, 15, 5, 6, 28, 4, 19, 25, 38, 29,
            20, 43, 35, 26, 38, 44, 29, 51, 14, 23, 16, 5, 34, 33, 52, 35, 60, 7, 50, 17,
            41, 53, 61, 62, 64, 3, 2, 71, 70, 80, 79, 68, 67, 54, 69, 77, 76, 63, 78, 9,
            10, 36, 18
        ])
        XCTAssertEqual(game.playCount, 83)
        XCTAssertEqual(game.turn, .white)
        XCTAssertEqual(game.policyMove(minimumPrior: 0.69), .place(0))
        XCTAssertNil(game.score.territory[0])
        XCTAssertTrue(game.neighbors(0).contains { game.stones[$0] == .white })
        let move = try XCTUnwrap(game.placement(0, by: .white))
        XCTAssertTrue(move.captured.isEmpty)
        let liberties = game.chain(0, on: move.board).boundary.filter { move.board[$0] == nil }
        XCTAssertEqual(liberties.count, 1)
        XCTAssertEqual(game.computerMove(difficulty: .hard), .place(27))
    }

    // Pass and resume to vary the number of plays without changing stones.
    // Scoring actions themselves must not advance either endgame threshold.
    private func position(size: GoSize, plays: Int, stones: [Int]) throws -> GoGame {
        var game = GoGame(size: size)
        for _ in 0..<((plays - stones.count) / 2) {
            for action in [GoMove.pass, .pass, .resume] {
                XCTAssertTrue(game.play(action, by: try XCTUnwrap(game.turn)))
            }
        }
        for p in stones {
            XCTAssertTrue(game.play(.place(p), by: try XCTUnwrap(game.turn)))
        }
        XCTAssertEqual(game.playCount, plays)
        return game
    }

    func testEndgameFilterStartsAtOnePlayPerIntersection() throws {
        for (size, stones, invasion) in [(GoSize.nine, [30, 48, 50], 40),
                                        (.thirteen, [42, 68, 126], 120),
                                        (.nineteen, [60, 79, 300], 59)] {
            let area = size.rawValue * size.rawValue
            let early = try position(size: size, plays: area - 2, stones: stones)
            let late = try position(size: size, plays: area, stones: stones)
            XCTAssertEqual(early.stones, late.stones)
            XCTAssertEqual(early.computerMove(difficulty: .expert), .place(invasion))
            XCTAssertEqual(late.policyMove(minimumPrior: 0), .place(invasion))
            XCTAssertNil(late.score.territory[invasion])
            XCTAssertFalse(late.neighbors(invasion).contains { late.stones[$0] == .white })
            for level in [BoardDifficulty.medium, .hard, .expert] {
                guard case .place(let p) = late.computerMove(difficulty: level) else {
                    XCTFail("Expected a supported extension on \(size) at \(level)")
                    continue
                }
                XCTAssertNil(late.score.territory[p])
                XCTAssertTrue(late.neighbors(p).contains { late.stones[$0] == .white })
                let board = try XCTUnwrap(late.placement(p, by: .white)).board
                let liberties = late.chain(p, on: board).boundary.filter { board[$0] == nil }
                XCTAssertGreaterThanOrEqual(liberties.count, 2)
            }
        }
    }

    func testEndgameStillAllowsSupportedPolicyMovesAndCaptures() throws {
        let supported = try position(size: .nine, plays: 81, stones: [30, 41, 50])
        XCTAssertEqual(supported.policyMove(minimumPrior: 0.60), .place(40))
        XCTAssertEqual(supported.computerMove(difficulty: .expert), .place(40))
        for size in GoSize.allCases {
            let n = size.rawValue, area = n * n
            let quiet = try position(size: size, plays: 2 * area, stones: [0, area - 1])
            let ko = try position(size: size, plays: 2 * area,
                                  stones: [1, 2, n, n + 3, 2 * n + 1, 2 * n + 2, area - 1, n + 1])
            for level in [BoardDifficulty.easy, .medium, .hard, .expert] {
                XCTAssertEqual(quiet.computerMove(difficulty: level), .pass)
                XCTAssertEqual(ko.computerMove(difficulty: level), .place(n + 2))
            }
        }
    }

    func testPolicyPriorOnlyOverridesLocalPlayWithEnoughSupport() throws {
        let game = GoGame()
        XCTAssertNil(game.policyMove(minimumPrior: 1))
        let suggestion = try XCTUnwrap(game.policyMove(minimumPrior: 0))
        var played = game
        XCTAssertTrue(played.play(suggestion, by: .black))
        XCTAssertEqual(try restored(game).policyMove(minimumPrior: 0), suggestion)
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        XCTAssertNil(game.policyMove(minimumPrior: 0, budget: expired))
    }

    func testCancelledPolicyDecisionsDoNotSubmitFallbackMoves() async {
        let choices = await Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return [BoardDifficulty.medium, .hard, .expert].map { GoGame().computerMove(difficulty: $0) }
        }.value
        XCTAssertEqual(choices, [nil, nil, nil])
    }

    func testCancelledUltimateDoesNotPass() async {
        let decisions = await Task.detached {
            var game = GoGame()
            withUnsafeCurrentTask { $0?.cancel() }
            let first = game.computerMove(difficulty: .ultimate)
            _ = game.play(.pass, by: .black)
            return [first, game.computerMove(difficulty: .ultimate)]
        }.value
        XCTAssertEqual(decisions, [nil, nil])
    }

    func testUltimateStillRepliesWhenTheBudgetHasAlreadyExpired() throws {
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        var game = GoGame()
        XCTAssertTrue(game.play(.place(40), by: .black))
        let move = try XCTUnwrap(game.searchMove(budget: expired))
        XCTAssertTrue(game.play(move, by: .white))

        var passed = GoGame()
        XCTAssertTrue(passed.play(.pass, by: .black))
        let reply = try XCTUnwrap(passed.replyToPass(.white, budget: expired))
        XCTAssertTrue(passed.play(reply, by: .white))
        XCTAssertTrue(passed.scoring)
    }

    func testNetworkMatchesEmptyBoardReference() throws {
        let network = try XCTUnwrap(GoNetwork.shared)
        let result = network.predict(GoGame(), side: .black)
        let weights = result.policy.map { exp($0) }
        XCTAssertEqual(weights.count, 82)
        // Independent raw inference, symmetry 0, 7.5 komi, positional superko.
        XCTAssertEqual(weights[31] / weights.reduce(0, +), 0.235912, accuracy: 0.0001)
        XCTAssertEqual(result.value, -0.450282, accuracy: 0.0001)
        XCTAssertEqual(result.lead, -0.959, accuracy: 0.001)
        XCTAssertEqual(result.ownership[40], 0.197926, accuracy: 0.0001)
        XCTAssertThrowsError(try GoNetwork(Data()))
    }

    private func networkBans(_ game: GoGame) throws -> [Int] {
        let budget = PracticeBudget()
        let (planes, _) = game.networkInputs(for: try XCTUnwrap(game.turn), ladders: GoLadders(game, budget: budget),
                                            history: LadderHistory(game, budget: budget))
        return game.stones.indices.filter { planes[$0 * 22 + 6] != 0 }
    }

    func testNetworkExcludesSuicideFromSuperko() throws {
        let game = try position([12, 70, 35, 76, 9, 0, 1])
        XCTAssertFalse(game.canPlace(0))
        XCTAssertEqual(try networkBans(game), [])
        // KataGo raw inference with the bundled ten-block network and symmetry 0.
        let prediction = try XCTUnwrap(GoNetwork.shared).predict(game, side: .white)
        XCTAssertEqual(prediction.lead, 5.375, accuracy: 0.002)
    }

    func testNetworkKeepsSuperkoThroughScoringAndRestoration() throws {
        var game = try position([1, 2, 9, 12, 19, 20, 80, 10, 11])
        XCTAssertEqual(try networkBans(game), [10])
        for move in [GoMove.pass, .pass, .resume] {
            XCTAssertTrue(game.play(move, by: try XCTUnwrap(game.turn)))
        }
        game = try restored(game)
        XCTAssertTrue(game.lastCaptures.isEmpty)
        XCTAssertFalse(game.canPlace(10))
        XCTAssertEqual(try networkBans(game), [10])
        XCTAssertTrue(game.play(.place(71), by: .white))
        XCTAssertTrue(game.play(.place(72), by: .black))
        XCTAssertTrue(game.canPlace(10))
        XCTAssertEqual(try networkBans(game), [])
    }

    func testWhiteNetworkPredictionWithHistoryAndLegalMask() throws {
        var game = GoGame(size: .thirteen)
        for point in [120, 48, 43] {
            let side = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(.place(point), by: side))
        }
        let result = try XCTUnwrap(GoNetwork.shared).predict(game, side: .white)
        let weights = result.policy.enumerated().map { i, value in
            i == game.stones.count || game.canPlace(i) ? exp(value) : 0
        }
        XCTAssertEqual(weights[126] / weights.reduce(0, +), 0.445370, accuracy: 0.0002)
        XCTAssertEqual(result.value, 0.245494, accuracy: 0.0002)
        XCTAssertEqual(result.lead, 1.263, accuracy: 0.001)
        XCTAssertEqual(result.ownership[120], -0.784463, accuracy: 0.0002)
        let original = game
        let action = try XCTUnwrap(game.computerMove(difficulty: .ultimate))
        XCTAssertEqual(game, original)
        XCTAssertTrue(game.play(action, by: .white))
    }

    func testLowerLevelsIgnoreCanceledScoringEditsAtStrategyThresholds() throws {
        func compare(size: GoSize, moves: [Int], next: Int, edits: Int, levels: [BoardDifficulty]) throws {
            var game = GoGame(size: size)
            for p in moves {
                XCTAssertTrue(game.play(.place(p), by: try XCTUnwrap(game.turn)))
            }
            for _ in 0..<2 { XCTAssertTrue(game.play(.pass, by: try XCTUnwrap(game.turn))) }
            let marker = try XCTUnwrap(game.stones.firstIndex { $0 != nil })
            func resume(_ count: Int) throws -> GoGame {
                var copy = game
                let side = try XCTUnwrap(copy.turn)
                for _ in 0..<count { XCTAssertTrue(copy.play(.mark(marker), by: side)) }
                XCTAssertTrue(copy.play(.resume, by: side))
                XCTAssertTrue(copy.play(.place(next), by: side))
                return try restored(copy)
            }
            let direct = try resume(0)
            let edited = try resume(edits)
            XCTAssertEqual(direct.stones, edited.stones)
            XCTAssertEqual(direct.playCount, edited.playCount)
            for level in levels {
                let move = try XCTUnwrap(direct.computerMove(difficulty: level))
                XCTAssertEqual(edited.computerMove(difficulty: level), move)
            }
        }
        // Crossing 56 recorded actions used to change Easy White's reply.
        try compare(size: .thirteen, moves: [
            9, 42, 43, 48, 47, 120, 55, 126, 61, 107, 113, 121, 125, 44, 94, 46, 122, 68,
            81, 74, 57, 100, 59, 124, 123, 69, 56, 70, 82, 73, 60, 72, 83, 99, 112, 109,
            111, 96, 137, 95, 98, 85, 110, 29, 30, 35, 34, 41, 54, 49
        ], next: 21, edits: 2, levels: [.easy])
        try compare(size: .thirteen, moves: [
            42, 100, 43, 34, 44, 66, 55, 105, 68, 113, 67, 138, 45, 97, 46, 110, 47, 107,
            33, 21, 20, 94, 81, 5, 35, 52, 22, 157, 8, 85, 60, 135, 61, 118, 74, 80, 87
        ], next: 126, edits: 2, levels: [.hard])
        for size in GoSize.allCases {
            try compare(size: size, moves: [1], next: 2, edits: 2 * size.rawValue * size.rawValue,
                        levels: [.easy, .medium, .hard, .expert])
        }
    }

    func testUltimateIgnoresScoringEditsInResumedPlay() throws {
        func resumed(_ edits: [GoMove]) throws -> GoGame {
            var game = try position([40, 42])
            for move in [GoMove.pass, .pass] + edits + [.resume, .place(28)] {
                XCTAssertTrue(game.play(move, by: try XCTUnwrap(game.turn)))
            }
            return try restored(game)
        }
        let direct = try resumed([])
        let edited = try resumed([.mark(40), .mark(40), .accept])
        XCTAssertEqual(direct.stones, edited.stones)
        XCTAssertEqual(edited.turn, .white)
        XCTAssertEqual(edited.playCount, 5)
        XCTAssertEqual(edited.computerMove(difficulty: .ultimate), direct.computerMove(difficulty: .ultimate))
        let budget = PracticeBudget()
        for game in [direct, edited] {
            let (planes, globals) = game.networkInputs(for: .white, ladders: GoLadders(game, budget: budget),
                                                        history: LadderHistory(game, budget: budget))
            XCTAssertEqual(Array(globals.prefix(5)), [0, 1, 1, 0, 0])
            for (age, point) in [(0, 28), (3, 42), (4, 40)] {
                XCTAssertEqual(planes[point * 22 + 9 + age], 1)
            }
        }
        var undone = edited
        XCTAssertTrue(undone.undo())
        XCTAssertEqual(undone.playCount, 4)
    }

    func testNetworkOnNineteenWithNearbyStones() throws {
        var game = GoGame(size: .nineteen)
        for p in [60, 300, 290, 72, 309, 318] {
            XCTAssertTrue(game.play(.place(p), by: try XCTUnwrap(game.turn)))
        }
        let result = try XCTUnwrap(GoNetwork.shared).predict(game, side: .black)
        let weights = result.policy.enumerated().map { i, value in
            i == game.stones.count || game.canPlace(i) ? exp(value) : 0
        }
        XCTAssertEqual(weights[268] / weights.reduce(0, +), 0.541601, accuracy: 0.0002)
        XCTAssertEqual(result.value, -0.266296, accuracy: 0.0002)
    }

    func testLadderAndBreaker() throws {
        let budget = PracticeBudget()
        let chase = try position([20, 11, 72, 19, 73, 12, 74])
        let ladders = GoLadders(chase, budget: budget)
        XCTAssertTrue(ladders.trapped.contains(20))
        XCTAssertTrue(ladders.attacks.contains(29))
        let breaker = try position([20, 11, 72, 19, 73, 12, 50])
        XCTAssertFalse(GoLadders(breaker, budget: budget).trapped.contains(20))
    }

    func testLadderInputsFollowSavedHistory() throws {
        let budget = PracticeBudget()
        let game = try restored(position([20, 11, 72, 19, 73, 12, 74, 29, 21]))
        let history = LadderHistory(game, budget: budget)
        let ladders = GoLadders(game, budget: budget)
        let (planes, _) = game.networkInputs(for: .white, ladders: ladders, history: history)
        for feature in 14...16 { XCTAssertEqual(planes[20 * 22 + feature], 1) }
        XCTAssertEqual(planes[22 * 22 + 17], 1)
        let result = try XCTUnwrap(GoNetwork.shared).predict(game, side: .white)
        XCTAssertEqual(result.lead, 27.809, accuracy: 0.002)
    }

    private func position(_ points: [Int]) throws -> GoGame {
        var game = GoGame()
        for point in points {
            XCTAssertTrue(game.play(.place(point), by: try XCTUnwrap(game.turn)), "Point \(point)")
        }
        return game
    }

    private func restored(_ game: GoGame) throws -> GoGame {
        try JSONDecoder().decode(GoGame.self, from: JSONEncoder().encode(game))
    }

    func testEasyWhiteTakesOpenSpaceAndBlackContestsIt() {
        for (size, first, reply, contact) in [(GoSize.nine, 20, 24, 23), (.thirteen, 42, 48, 47)] {
            var game = GoGame(size: size)
            XCTAssertTrue(game.play(.place(first), by: .black))
            XCTAssertEqual(game.computerMove(difficulty: .easy), .place(reply))
            XCTAssertTrue(game.play(.place(reply), by: .white))
            XCTAssertEqual(game.computerMove(difficulty: .easy), .place(contact))
            XCTAssertEqual(game.computerMove(), game.computerMove(difficulty: .medium))
        }
    }

    func testBlackContestsWhiteSpaceOnTheSmallBoard() throws {
        let game = try position([46, 52, 16, 19])
        for difficulty in [BoardDifficulty.medium, .hard] {
            // Contest the open third line beside White instead of extending at 47.
            XCTAssertEqual(game.computerMove(difficulty: difficulty), .place(20))
        }
        XCTAssertEqual(game.score.white, 2 + GoScore.komi)
        XCTAssertEqual(GoScore.komi, 7.5)
    }

    func testExpertExtendsIntoSpaceWithMoreLiberties() throws {
        let game = try position([59, 64, 12, 15, 24, 23])
        XCTAssertEqual(game.computerMove(difficulty: .hard), .place(33))
        XCTAssertEqual(game.computerMove(difficulty: .expert), .place(33))
        XCTAssertEqual(try restored(game).computerMove(difficulty: .expert), .place(33))
    }

    func testExpertReinforcesBeforeAtari() throws {
        let game = try position([46, 52, 16, 19, 20, 51, 10, 28, 37])
        // White's chain at 19 and 28 has three liberties. Extending at 29
        // opens a fourth before Black can press it against the edge.
        XCTAssertEqual(game.computerMove(difficulty: .expert), .place(29))
        XCTAssertEqual(try restored(game).computerMove(difficulty: .expert), .place(29))
    }

    func testExpertPassesInsteadOfInvadingTwoPointEyes() throws {
        // Two unbroken columns separate the sides. Black has three two-point
        // eyes on the left edge. White has the rest of the board.
        var points = (0..<9).flatMap { [$0 * 9 + 1, $0 * 9 + 2] }
        points += [18, 3, 45, 30, 72]
        var game = try position(points)
        XCTAssertEqual(game.computerMove(difficulty: .expert), .pass)
        XCTAssertTrue(game.play(.place(0), by: .white))
        XCTAssertTrue(game.play(.place(9), by: .black))
        XCTAssertEqual(game.lastCaptures, [0])
    }

    func testExpertStillTakesKoWithOneLiberty() throws {
        var game = try position([1, 2, 9, 12, 19, 20, 80, 10])
        let move = try XCTUnwrap(game.computerMove(difficulty: .expert))
        XCTAssertEqual(move, .place(11))
        XCTAssertTrue(game.play(move, by: .black))
        XCTAssertEqual(game.lastCaptures, [10])
        XCTAssertFalse(game.canPlace(10))
    }

    func testEasyAvoidsAnUnnecessarySelfAtari() throws {
        // The tempting central contact at 40 leaves only one liberty.
        let game = try position([0, 31, 8, 39, 80, 41])
        XCTAssertTrue(game.canPlace(40))
        let move = try XCTUnwrap(game.computerMove(difficulty: .easy))
        XCTAssertNotEqual(move, .place(40))
        XCTAssertNotEqual(move, .pass)
    }

    func testCornerCaptureSuicideAndIllegalTurns() throws {
        let capture = try position([9, 0, 1])
        XCTAssertNil(capture.stones[0])
        XCTAssertEqual(capture.lastCaptures, [0])
        var game = try position([1, 80, 9])
        let original = game
        for point in [0, -1, 80, 81, Int.max] {
            XCTAssertFalse(game.play(.place(point), by: .white))
        }
        XCTAssertFalse(game.play(.pass, by: .black))
        XCTAssertFalse(game.play(.mark(1), by: .white))
        XCTAssertEqual(game, original)
    }

    func testMultiStoneCapture() throws {
        let game = try position([9, 0, 10, 1, 2])
        XCTAssertEqual(game.lastCaptures, [0, 1])
        XCTAssertNil(game.stones[0])
        XCTAssertNil(game.stones[1])
    }

    func testKoPersistsThroughRecoveryAndResume() throws {
        var game = try restored(position([1, 2, 9, 12, 19, 20, 80, 10, 11]))
        XCTAssertEqual(game.lastCaptures, [10])
        XCTAssertFalse(game.play(.place(10), by: .white))
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertTrue(game.play(.pass, by: .black))
        XCTAssertTrue(game.play(.resume, by: .white))
        XCTAssertFalse(game.play(.place(10), by: .white))
        XCTAssertTrue(game.play(.place(50), by: .white))
        XCTAssertTrue(game.play(.place(55), by: .black))
        XCTAssertTrue(game.play(.place(10), by: .white))
        XCTAssertEqual(game.lastCaptures, [11])
        XCTAssertTrue(game.undo())
        XCTAssertTrue(game.canPlace(10))
    }

    func testOppositeCornersLeaveSharedSpaceNeutralAndWhiteWinsByKomi() throws {
        var game = try position([0, 80])
        XCTAssertTrue(game.play(.pass, by: .black))
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertTrue(game.scoring)
        XCTAssertEqual(game.score.black, 1)
        XCTAssertEqual(game.score.white, 8.5)
        XCTAssertTrue(game.play(.accept, by: .black))
        XCTAssertNil(game.winner)
        game = try restored(game)
        XCTAssertTrue(game.play(.accept, by: .white))
        XCTAssertEqual(game.winner, .white)
    }

    func testScoringRequiresTwoApprovalsOfSamePosition() throws {
        var game = try position([1, 79, 9, 78])
        XCTAssertTrue(game.play(.pass, by: .black))
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertTrue(game.scoring)
        XCTAssertFalse(game.play(.place(0), by: .black))
        XCTAssertFalse(game.play(.mark(0), by: .black))
        XCTAssertEqual(game.score.black, 3)
        XCTAssertEqual(game.score.white, 9.5)
        XCTAssertTrue(game.play(.accept, by: .black))
        XCTAssertFalse(game.play(.accept, by: .black))
        XCTAssertTrue(game.play(.mark(78), by: .white))
        XCTAssertEqual(game.dead, [78, 79])
        XCTAssertEqual(game.score.black, 81)
        XCTAssertNil(game.acceptedBy)
        XCTAssertTrue(game.play(.mark(79), by: .white))
        XCTAssertTrue(game.dead.isEmpty)
        XCTAssertTrue(game.play(.accept, by: .white))
        game = try restored(game)
        XCTAssertEqual(game.turn, .black)
        XCTAssertTrue(game.play(.accept, by: .black))
        XCTAssertEqual(game.winner, .white)
        XCTAssertNil(game.turn)
        XCTAssertFalse(game.play(.resume, by: .white))
        XCTAssertEqual(try restored(game), game)
        XCTAssertEqual(game.replay(through: 4).turn, .black)
        XCTAssertTrue(game.rematch())
        XCTAssertEqual(game.blackSeat, 1)
        XCTAssertTrue(game.moves.isEmpty)
    }

    func testCancellingAnApprovalKeepsMarksAndRestoresTheApprovingTurn() throws {
        var game = try position([1, 79])
        XCTAssertTrue(game.play(.pass, by: .black))
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertTrue(game.play(.mark(79), by: .black))
        let marked = game
        XCTAssertTrue(game.play(.accept, by: .black))
        game.cancelScoreApproval()
        game.cancelScoreApproval()
        XCTAssertEqual(game, marked)
        XCTAssertEqual(try restored(game), marked)
        XCTAssertTrue(game.play(.accept, by: .black))
        XCTAssertTrue(game.play(.accept, by: .white))
        let result = game
        game.cancelScoreApproval()
        XCTAssertEqual(game, result)
    }

    func testScoringDisputeResumesOriginalTurn() throws {
        var game = try position([40])
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertTrue(game.play(.pass, by: .black))
        XCTAssertTrue(game.play(.mark(40), by: .white))
        XCTAssertTrue(game.play(.accept, by: .white))
        XCTAssertTrue(game.play(.resume, by: .black))
        XCTAssertTrue(game.dead.isEmpty)
        XCTAssertNil(game.acceptedBy)
        XCTAssertEqual(game.turn, .white)
        XCTAssertFalse(game.undo())
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertFalse(game.scoring)
        XCTAssertTrue(game.resign(.white))
        XCTAssertEqual(try restored(game).winner, .black)
    }

    func testInvalidHistoriesRejected() throws {
        let opening = try position([0])
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(opening)) as? [String: Any])
        let moves = try XCTUnwrap(data["moves"] as? [Any])
        data["moves"] = moves + moves
        XCTAssertThrowsError(try JSONDecoder().decode(GoGame.self, from: JSONSerialization.data(withJSONObject: data)))
    }

    func testOnlyUltimateFinishesACaptureAfterPassWhenBehind() throws {
        var game = try position([1, 0, 80])
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertEqual(game.score.winner, .white)
        let saved = try restored(game)
        for level in BoardDifficulty.allCases where level != .ultimate {
            XCTAssertEqual(game.computerMove(difficulty: level), .pass)
        }
        let move = try XCTUnwrap(game.computerMove(difficulty: .ultimate))
        XCTAssertEqual(move, .place(9))
        XCTAssertEqual(game, saved)
        XCTAssertTrue(game.play(move, by: .black))
        XCTAssertEqual(game.lastCaptures, [0])
        XCTAssertFalse(game.scoring)
        XCTAssertEqual(game.score.winner, .black)
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertEqual(game.computerMove(difficulty: .ultimate), .pass)
        XCTAssertTrue(game.play(.pass, by: .black))
        XCTAssertTrue(game.scoring)
        XCTAssertEqual(try restored(game), game)
    }

    func testUltimateAvoidsSnapbackWhenAnotherCaptureWinsOnTheBoard() throws {
        var game = try position([
            1, 0, 18, 10, 2, 19, 3, 27, 45, 80, 46, 39, 47, 21, 48, 20, 49, 32, 50,
            25, 51, 40, 54, 17, 56, 15, 58, 30, 60, 28, 61, 36, 63, 22, 64, 16, 65,
            31, 66, 8, 67, 37, 68, 13, 69, 29, 72, 7, 74, 38, 76, 41, 78, 44, 79
        ])
        XCTAssertTrue(game.play(.pass, by: .white))
        game = try restored(game)
        XCTAssertEqual(game.score.white - Double(game.score.black), 0.5)
        var trap = game
        XCTAssertTrue(trap.play(.place(9), by: .black))
        XCTAssertEqual(trap.lastCaptures, [0])
        XCTAssertTrue(trap.play(.place(0), by: .white))
        XCTAssertEqual(trap.lastCaptures, [9, 18])
        let move = try XCTUnwrap(game.computerMove(difficulty: .ultimate))
        XCTAssertEqual(move, .place(71))
        XCTAssertTrue(game.play(move, by: .black))
        XCTAssertEqual(game.lastCaptures, [80])
        XCTAssertEqual(game.score.winner, .black)
        for point in game.stones.indices where game.canPlace(point) {
            var reply = game
            XCTAssertTrue(reply.play(.place(point), by: .white))
            XCTAssertEqual(reply.score.winner, .black)
        }
    }

    func testUltimatePlaysOutASurroundedGroupAcrossPasses() throws {
        // A 9×9 endgame from external seed 21212. White has a seven-stone
        // chain with two liberties. Both moves must be legal placements.
        var game = try position([
            21, 51, 34, 55, 41, 58, 48, 57, 47, 46, 56, 65, 64, 66, 37, 63,
            50, 60, 42, 28, 45, 73, 38, 20, 12, 11, 29, 27, 36, 9, 19, 18,
            1, 10, 2, 52, 43, 49, 40, 44, 35, 53, 59, 68, 54, 64, 30, 69, 3
        ])
        XCTAssertEqual(game.score.white - Double(game.score.black), 3.5)
        for target in [0, 19] {
            XCTAssertTrue(game.play(.pass, by: .white))
            game = try restored(game)
            let move = try XCTUnwrap(game.computerMove(difficulty: .ultimate))
            XCTAssertEqual(move, .place(target))
            XCTAssertTrue(game.play(move, by: .black))
            XCTAssertEqual(game.turn, .white)
            XCTAssertFalse(game.scoring)
        }
        XCTAssertEqual(game.lastCaptures, [9, 10, 11, 18, 20, 27, 28])
        XCTAssertEqual(Double(game.score.black) - game.score.white, 13.5)
        XCTAssertTrue(game.play(.pass, by: .white))
        XCTAssertEqual(game.computerMove(difficulty: .ultimate), .pass)
    }

    func testUltimatePassesWhenAheadEvenWithACaptureOrBehindWithoutOne() throws {
        var ahead = try position([0, 1])
        XCTAssertTrue(ahead.play(.pass, by: .black))
        XCTAssertEqual(ahead.score.winner, .white)
        XCTAssertTrue(ahead.canPlace(9))
        XCTAssertEqual(ahead.computerMove(difficulty: .ultimate), .pass)
        var behind = try position([20, 60, 30])
        XCTAssertTrue(behind.play(.pass, by: .white))
        XCTAssertEqual(behind.score.winner, .white)
        XCTAssertEqual(behind.computerMove(difficulty: .ultimate), .pass)
    }

    func testAllSizesAndPracticeLevelsFinishAfterPass() throws {
        for size in GoSize.allCases {
            for difficulty in BoardDifficulty.allCases {
                var game = GoGame(size: size)
                let move = try XCTUnwrap(game.computerMove(difficulty: difficulty))
                XCTAssertTrue(game.play(move, by: .black))
                XCTAssertTrue(game.play(.pass, by: .white))
                XCTAssertEqual(game.computerMove(difficulty: difficulty), .pass)
                XCTAssertTrue(game.play(.pass, by: .black))
                XCTAssertTrue(game.play(.accept, by: .white))
                XCTAssertEqual(game.computerMove(difficulty: difficulty), .accept)
                XCTAssertTrue(game.play(.accept, by: .black))
                XCTAssertTrue(game.rematch())
                XCTAssertEqual(game.size, size)
            }
        }
    }
}
