import Foundation
@testable import BoardKit
import XCTest
@testable import JunqiCore

final class JunqiGameTests: XCTestCase {
    private func roundTrip<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    /// Preserve a legal army while fixing the ranks used by a reference line.
    private func layout(_ seat: Int, placing changes: [(Int, JunqiRank)]) -> [JunqiRank] {
        let board = JunqiBoard(variant: .hidden)
        let points = board.home(for: seat)
        var ranks: [JunqiRank] = [
            .engineer, .flag, .mine, .mine, .mine, .brigade, .bomb, .bomb, .battalion, .company,
            .engineer, .battalion, .regiment, .company, .platoon, .regiment, .army,
            .brigade, .division, .division, .commander, .company, .engineer, .platoon, .platoon,
        ]
        var fixed = Set<Int>()
        for (point, rank) in changes {
            let index = points.firstIndex(of: point)!
            let source = ranks.indices.first { !fixed.contains($0) && ranks[$0] == rank }!
            ranks.swapAt(index, source)
            fixed.insert(index)
        }
        XCTAssertTrue(board.valid(ranks, for: seat))
        return ranks
    }

    private func duel(_ variant: JunqiVariant = .hidden,
                      target: JunqiRank = .platoon) -> JunqiGame {
        var game = JunqiGame(variant: variant)
        XCTAssertTrue(game.play(.deploy(layout(0, placing: [(30, .commander)])), by: 0))
        let other = layout(1, placing: [
            (1, .flag), (0, .engineer), (5, .brigade), (10, .battalion),
            (15, .company), (20, .platoon), (25, target),
        ])
        XCTAssertTrue(game.play(.deploy(other), by: 1))
        return game
    }

    func testCancelledCoveredSearchDoesNotPlayItsFallback() async {
        let view = duel().view(for: 0)
        let decision = await Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return view.computerMove(difficulty: .ultimate)
        }.value
        XCTAssertNil(decision)
    }

    func testCoveredSearchStillPlaysAfterDeadlineBeforeFirstCandidate() throws {
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        for variant in [JunqiVariant.hidden, .teamHidden, .teamOpen] {
            var game = JunqiGame(variant: variant)
            for seat in 0..<variant.seatCount {
                XCTAssertTrue(game.play(.deploy(layout(seat % 2, placing: [])), by: seat))
            }
            let view = try roundTrip(game.view(for: 0))
            let action = try XCTUnwrap(view.coveredMove(for: 0, budget: expired))
            XCTAssertTrue(game.play(action, by: 0))
        }
    }

    func testEasyPrefersSurvivingAnOpenBattle() {
        let target = JunqiMove.move(from: 30, to: 25)
        let winning = duel(.open, target: .platoon)
        let exchange = duel(.open, target: .commander)
        XCTAssertEqual(winning.computerMove(difficulty: .easy), target)
        XCTAssertNotEqual(exchange.computerMove(difficulty: .easy), target)
    }

    func testSaferFlipsAvoidExposingAPieceNextToAnEnemyCommander() throws {
        let board = JunqiBoard(variant: .flip)
        let points = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiGame.flipArmy
        deck.swapAt(points.firstIndex(of: 0)!, deck.firstIndex(of: .init(owner: 0, rank: .commander))!)
        var game = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        XCTAssertTrue(game.play(.flip(0), by: 0))
        for level in [BoardDifficulty.medium, .hard, .expert] {
            let move = try XCTUnwrap(game.view(for: 1).computerMove(difficulty: level))
            guard case .flip(let target) = move else { return XCTFail("Expected a flip") }
            XCTAssertTrue(game.view(for: 1).canFlip(target))
            XCTAssertFalse([1, 5].contains(target))
        }
    }

    func testUltimateFlipsOnAnApproachToTheExposedFlagWithoutKnowingTheDeck() throws {
        let board = JunqiBoard(variant: .flip)
        let points = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiGame.flipArmy
        deck.swapAt(points.firstIndex(of: 0)!, deck.firstIndex(of: .init(owner: 0, rank: .flag))!)
        var a = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        // Change the actual piece at 5 while preserving every public event.
        let index = try XCTUnwrap(points.firstIndex(of: 5))
        deck.swapAt(index, deck.firstIndex { $0.owner == 0 && $0.rank == .engineer }!)
        var b = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        XCTAssertNotEqual(a, b)
        XCTAssertTrue(a.play(.flip(0), by: 0))
        XCTAssertTrue(b.play(.flip(0), by: 0))
        XCTAssertEqual(a.view(for: 1), b.view(for: 1))
        // The other adjacent station, 1, is a headquarters. It cannot attack.
        for game in [a, b] {
            let view = try roundTrip(game.view(for: 1))
            XCTAssertEqual(view.computerMove(difficulty: .ultimate), .flip(5))
            XCTAssertFalse(view.unflippedRanks(for: 0).contains(.flag))
            XCTAssertEqual(view.unflippedRanks(for: 1), JunqiRank.armySet)
        }
    }

    func testFlipGameThroughFlagCaptureAndReplay() throws {
        let board = JunqiBoard(variant: .flip)
        let points = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiGame.flipArmy
        deck.swapAt(points.firstIndex(of: 30)!, deck.firstIndex(of: .init(owner: 0, rank: .commander))!)
        deck.swapAt(points.firstIndex(of: 25)!, deck.firstIndex(of: .init(owner: 1, rank: .flag))!)
        var game = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        let opening = game.view(for: 0)
        XCTAssertEqual(opening.pieces.compactMap { $0 }.count, 50)
        XCTAssertTrue(opening.pieces.compactMap { $0 }.allSatisfy { $0.owner == nil && $0.rank == nil })
        XCTAssertFalse(opening.canFlip(-1))
        XCTAssertFalse(opening.canFlip(36))
        XCTAssertTrue(opening.canFlip(30))
        XCTAssertFalse(game.play(.flip(30), by: 1))
        XCTAssertTrue(game.play(.flip(30), by: 0))
        XCTAssertFalse(game.play(.flip(30), by: 1))
        XCTAssertTrue(game.play(.flip(25), by: 1))
        game = try roundTrip(game)
        XCTAssertEqual(game.computerMove(), .move(from: 30, to: 25))
        XCTAssertEqual(game.computerMove(difficulty: .ultimate), .move(from: 30, to: 25))
        XCTAssertTrue(game.play(.move(from: 30, to: 25), by: 0))
        XCTAssertEqual(game.result, .win(0))
        XCTAssertNil(game.turn)
        XCTAssertFalse(game.play(.flip(31), by: 1))
        XCTAssertEqual(game.nextRound().turn, 1)
        let final = try roundTrip(game.view(for: 0))
        XCTAssertFalse(final.unflippedRanks(for: 1).contains(.flag))
        XCTAssertEqual(final.replay(at: 1)?.unflippedRanks(for: 1), JunqiRank.armySet)
        XCTAssertEqual(final.replay(at: 0), opening)
        XCTAssertEqual(final.replay(at: 1)?.pieces[25], JunqiPiece(owner: nil, rank: nil))
        XCTAssertNil(final.replay(at: 4))
        XCTAssertEqual(final.lastMove, .moved(from: 30, to: 25, battle: .flagCaptured))
    }

    func testHiddenAndOpenGamesThroughCaptureWithHostRestore() throws {
        for variant in [JunqiVariant.hidden, .open] {
            var game = duel(variant)
            let opening = game.view(for: 1)
            XCTAssertEqual(opening.pieces[30]?.rank, variant == .open ? .commander : nil)
            XCTAssertEqual(opening.moveCount, 0)
            XCTAssertEqual(opening.lastMove, .deployed)
            XCTAssertEqual(game.turn, 0)
            let path = [30, 25, 20, 15, 10, 5, 0, 1]
            for index in 0..<(path.count - 1) {
                if index == 3 {
                    let saved = game
                    game = try roundTrip(saved)
                    XCTAssertEqual(game, saved)
                }
                XCTAssertTrue(game.play(.move(from: path[index], to: path[index + 1]), by: 0))
                if index < path.count - 2 {
                    let waiting: JunqiMove = index.isMultiple(of: 2)
                        ? .move(from: 29, to: 23) : .move(from: 23, to: 29)
                    XCTAssertTrue(game.play(waiting, by: 1))
                }
            }
            let final = try roundTrip(game.view(for: 1))
            XCTAssertEqual(final.moveCount, 13)
            XCTAssertEqual(final.replay(at: 0), opening)
            XCTAssertEqual(final.replay(at: 1)?.pieces[25]?.rank, variant == .open ? .commander : nil)
            XCTAssertEqual(final.pieces[1]?.rank, variant == .open ? .commander : nil)
            XCTAssertEqual(final.lastMove, .moved(from: 0, to: 1, battle: .flagCaptured))
            XCTAssertEqual(final.result, .win(0))
            XCTAssertEqual(try roundTrip(game), game)
            XCTAssertEqual(game.nextRound().turn, 1)
        }
    }

    func testCommanderLossExposesFlagsOnlyFromThatTurn() throws {
        var game = duel(.hidden, target: .commander)
        let before = game.view(for: nil)
        XCTAssertFalse(before.pieces.contains { $0?.rank != nil })
        XCTAssertTrue(game.play(.move(from: 30, to: 25), by: 0))
        let after = try roundTrip(game.view(for: nil))
        XCTAssertEqual(after.lastMove, .moved(from: 30, to: 25, battle: .bothRemoved))
        XCTAssertNil(after.pieces[30])
        XCTAssertNil(after.pieces[25])
        XCTAssertEqual(after.pieces.compactMap { $0?.rank }, [.flag, .flag])
        let options = after.possibleRanks()
        for owner in 0..<2 {
            let home = after.board.home(for: owner)
            XCTAssertEqual(home.filter { options[$0].contains(.flag) }.count, 1)
            XCTAssertFalse(home.contains { options[$0].contains(.commander) })
            XCTAssertEqual(home.filter { before.possibleRanks()[$0].contains(.flag) }.count, 2)
        }
        XCTAssertEqual(after.replay(at: 0), before)
        XCTAssertTrue(after.targets(from: 29).isEmpty)
    }

    func testInvalidInputsDoNotMutateHostOrAdvanceTurn() throws {
        var game = JunqiGame(variant: .hidden, startingSeat: 1)
        let empty = game
        XCTAssertFalse(game.play(.deploy([]), by: 1))
        XCTAssertFalse(game.play(.flip(15), by: 1))
        XCTAssertFalse(game.play(.move(from: -1, to: Int.max), by: 1))
        XCTAssertFalse(game.play(.resign, by: 0))
        XCTAssertEqual(game, empty)
        XCTAssertTrue(game.play(.resign, by: 1))
        XCTAssertEqual(game.result, .win(0))
        XCTAssertEqual(try roundTrip(game), game)
        game = duel()
        let ready = game
        XCTAssertFalse(game.play(.deploy([]), by: 0))
        XCTAssertFalse(game.play(.move(from: 30, to: 10), by: 0))
        XCTAssertFalse(game.play(.move(from: 25, to: 30), by: 0))
        XCTAssertFalse(game.play(.move(from: Int.min, to: Int.max), by: 0))
        XCTAssertEqual(game, ready)
    }

    func testSeatAndSpectatorPrivacyBeforeAndAfterDeployment() throws {
        for variant in [JunqiVariant.hidden, .open, .teamHidden, .teamOpen] {
            let board = JunqiBoard(variant: variant)
            var rng = Repeatable()
            var game = JunqiGame(variant: variant)
            for seat in 0..<variant.seatCount {
                XCTAssertTrue(game.deploying)
                XCTAssertEqual(game.turn, seat)
                XCTAssertNil(game.view(for: seat).replay(at: 0))
                XCTAssertEqual(game.view(for: seat).pieces.compactMap { $0?.rank }.count, 0)
                XCTAssertTrue(game.play(.deploy(board.deployment(for: seat, using: &rng)), by: seat))
                if game.deploying {
                    XCTAssertEqual(game.view(for: seat).pieces.compactMap { $0?.rank }.count, 25)
                    XCTAssertEqual(game.view(for: nil).pieces.compactMap { $0?.rank }.count, 0)
                    for viewer in 0..<variant.seatCount {
                        let view = game.view(for: viewer)
                        for owner in 0...seat {
                            let visible = board.home(for: owner).compactMap { view.pieces[$0]?.rank }
                            XCTAssertEqual(visible.count, viewer == owner ? 25 : 0)
                        }
                    }
                    game = try roundTrip(game)
                }
            }
            XCTAssertEqual(game.turn, 0)
            for viewer in -1...variant.seatCount {
                let projected = try roundTrip(game.view(for: viewer))
                XCTAssertEqual(projected, game.view(for: viewer))
                XCTAssertEqual(projected, projected.replay(at: 0))
                for owner in 0..<variant.seatCount {
                    let visible = variant == .open || viewer == owner ||
                        (variant == .teamOpen && viewer == (owner + 2) % 4)
                    XCTAssertTrue(board.home(for: owner).allSatisfy {
                        projected.pieces[$0]?.owner == owner && (projected.pieces[$0]?.rank != nil) == visible
                    })
                }
            }
            XCTAssertEqual(game.view(for: nil), game.view(for: -1))
            XCTAssertTrue(game.play(.resign, by: 0))
            XCTAssertEqual(game.result, .win(1))
            XCTAssertEqual(game.view(for: nil).pieces.compactMap { $0?.rank }.count, variant == .open ? 50 : 0)
        }
    }

    func testOpenExpertKeepsAPlayableUnitAgainstABombTrade() throws {
        // Freeze the first 97 plies of deal 671. The bomb can trade for the
        // last platoon even though the exchange looks bad for material.
        let armies: [[JunqiRank]] = [
            [.engineer, .flag, .mine, .mine, .platoon, .regiment, .bomb, .mine,
             .division, .engineer, .company, .engineer, .division, .bomb, .platoon, .brigade,
             .battalion, .army, .brigade, .battalion, .company, .platoon, .commander, .regiment,
             .company],
            [.division, .battalion, .company, .flag, .mine, .platoon, .mine, .platoon,
             .mine, .brigade, .bomb, .commander, .engineer, .company, .company, .bomb,
             .engineer, .regiment, .regiment, .division, .brigade, .platoon, .battalion, .engineer,
             .army]
        ]
        let moves = [
            (32, 27), (29, 34), (27, 26), (25, 21), (30, 36), (34, 33), (35, 20), (24, 39),
            (44, 38), (33, 31), (49, 39), (19, 23), (38, 34), (28, 29), (20, 30), (31, 34),
            (39, 34), (29, 27), (34, 32), (14, 13), (43, 44), (9, 39), (26, 27), (22, 17),
            (44, 39), (4, 9), (39, 29), (5, 11), (54, 33), (9, 24), (30, 20), (21, 20),
            (40, 46), (16, 21), (27, 28), (21, 27), (32, 27), (24, 29), (28, 29), (13, 19),
            (29, 25), (19, 49), (25, 15), (49, 48), (45, 30), (17, 21), (50, 35), (12, 17),
            (47, 42), (7, 13), (33, 31), (2, 7), (37, 32), (7, 12), (55, 50), (48, 53),
            (50, 40), (23, 27), (15, 10), (27, 26), (32, 27), (18, 23), (10, 5), (26, 25),
            (27, 25), (11, 16), (5, 11), (23, 27), (11, 16), (27, 32), (36, 32), (12, 11),
            (25, 5), (17, 23), (30, 10), (23, 27), (35, 15), (27, 32), (31, 36), (13, 14),
            (40, 28), (32, 30), (51, 50), (30, 31), (50, 30), (14, 29), (28, 23), (29, 54),
            (23, 17), (54, 48), (59, 54), (21, 15), (54, 9), (11, 10), (16, 11), (48, 47),
            (9, 13)
        ]
        for start in 0...1 {
            func point(_ i: Int) -> Int { start == 0 ? i : 59 - i }
            var game = JunqiGame(variant: .open, startingSeat: start)
            for army in armies { XCTAssertTrue(game.play(.deploy(army), by: try XCTUnwrap(game.turn))) }
            for (from, to) in moves {
                XCTAssertTrue(game.play(.move(from: point(from), to: point(to)), by: try XCTUnwrap(game.turn)))
            }
            let actor = 1 - start
            let view = game.view(for: actor)
            var trap = game
            XCTAssertTrue(trap.play(.move(from: point(31), to: point(30)), by: actor))
            XCTAssertTrue(trap.play(.move(from: point(46), to: point(47)), by: start))
            XCTAssertEqual(trap.result, .win(start))

            let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
            var fallback = JunqiTactics(view: view, budget: expired, depthLimit: 2)
            var hot = JunqiTactics(view: view, budget: PracticeBudget(thermalState: .critical, lowPower: false),
                                   depthLimit: 2)
            for move in [view.computerMove(difficulty: .expert), hot.choose(for: actor), fallback.choose(for: actor)] {
                var after = game
                let choice = try XCTUnwrap(move)
                XCTAssertTrue(after.play(choice, by: actor))
                let opponent = after.view(for: start)
                for p in opponent.board.points {
                    for target in opponent.targets(from: p) {
                        var end = after
                        XCTAssertTrue(end.play(.move(from: p, to: target), by: start))
                        XCTAssertNotEqual(end.result, .win(start), "\(choice) permits \(p) → \(target)")
                    }
                }
            }
        }
    }

    func testOpenShortSearchBreaksALongQuietCircuit() throws {
        // Deal 22378 used to repeat a 28-ply circuit until the move limit.
        let armies: [[JunqiRank]] = [
            [.division, .flag, .platoon, .company, .division, .mine, .mine, .company, .mine,
             .company, .commander, .engineer, .engineer, .battalion, .battalion, .regiment,
             .brigade, .platoon, .bomb, .bomb, .platoon, .engineer, .regiment, .brigade, .army],
            [.platoon, .flag, .mine, .engineer, .battalion, .mine, .army, .mine, .platoon,
             .brigade, .bomb, .regiment, .engineer, .commander, .bomb, .division, .division,
             .platoon, .brigade, .battalion, .company, .regiment, .company, .company, .engineer]
        ]
        var game = JunqiGame(variant: .open)
        for (seat, army) in armies.enumerated() {
            XCTAssertTrue(game.play(.deploy(army), by: seat))
        }
        while let seat = game.turn {
            let move = try XCTUnwrap(game.computerMove(difficulty: seat == 0 ? .expert : .hard))
            guard game.play(move, by: seat) else { return XCTFail("Illegal move") }
        }
        XCTAssertNotEqual(game.result, .draw)
    }

    func testCoveredExpertBudgetIsVisibleFromEverySeatAsArmiesShrink() throws {
        for variant in [JunqiVariant.hidden, .teamHidden, .teamOpen] {
            var rng = Repeatable()
            var game = JunqiGame(variant: variant)
            let board = JunqiBoard(variant: variant)
            for seat in 0..<variant.seatCount {
                XCTAssertTrue(game.play(.deploy(board.deployment(for: seat, using: &rng)), by: seat))
            }
            XCTAssertFalse(game.view(for: 0).canUseSearchBudget(at: .expert))
            let threshold = variant == .hidden ? 38 : 84
            while game.view(for: 0).pieces.compactMap({ $0 }).count > threshold {
                let seat = try XCTUnwrap(game.turn)
                let move = try XCTUnwrap(game.computerMove())
                guard game.play(move, by: seat) else { return XCTFail("Illegal move") }
            }
            for seat in 0..<variant.seatCount {
                let view = game.view(for: seat)
                XCTAssertTrue(view.canUseSearchBudget(at: .expert))
                XCTAssertFalse(view.canUseSearchBudget(at: .hard))
            }
        }
    }

    func testHiddenExpertBreaksASixMoveCycleBeforeTheEndgame() throws {
        // Seed 22365. Hard and Expert previously circled 40–45–46 and
        // 5–10–11 all the way to the 240-move draw.
        let armies: [[JunqiRank]] = [
            [.mine, .flag, .mine, .bomb, .regiment, .platoon, .army, .engineer, .mine, .commander,
             .regiment, .brigade, .battalion, .platoon, .company, .battalion, .engineer, .bomb,
             .company, .division, .division, .brigade, .platoon, .engineer, .company],
            [.battalion, .mine, .company, .flag, .mine, .mine, .company, .bomb, .platoon, .company,
             .division, .engineer, .platoon, .commander, .regiment, .bomb, .division, .engineer,
             .brigade, .engineer, .brigade, .regiment, .battalion, .platoon, .army]
        ]
        var game = JunqiGame(variant: .hidden)
        for (seat, army) in armies.enumerated() {
            XCTAssertTrue(game.play(.deploy(army), by: seat))
        }
        // Recreate the decision directly. Hard now leaves the original line on ply seven.
        let moves = [
            (40, 36), (12, 17), (44, 38), (17, 21), (50, 46), (24, 23), (52, 48), (14, 13),
            (47, 42), (19, 24), (45, 40), (5, 11), (49, 44), (25, 30), (54, 49), (20, 25),
            (59, 54), (15, 20), (40, 45), (30, 35), (45, 30), (10, 15), (46, 40), (7, 12),
            (51, 46), (2, 7), (40, 35), (16, 17), (46, 40), (11, 16), (42, 46), (7, 11),
            (48, 42), (18, 19), (54, 48), (13, 18), (40, 45), (8, 13), (46, 40), (11, 5),
            (45, 46), (5, 10), (40, 45), (10, 11), (46, 40)
        ]
        for (from, to) in moves {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        let view = game.view(for: 1)
        XCTAssertGreaterThan(view.pieces.compactMap { $0 }.count, 38)
        XCTAssertTrue(game.view(for: 0).canUseSearchBudget(at: .expert))
        XCTAssertEqual(view.positionalMove(difficulty: .expert), .move(from: 11, to: 5))
        let retry = try XCTUnwrap(game.computerMove(difficulty: .expert))
        XCTAssertNotEqual(retry, .move(from: 11, to: 5))
        XCTAssertTrue(game.play(retry, by: 1))
    }

    func testDifficultyChangesDecisionsWithFixedDeployments() throws {
        var easyDiffers = false, hardDiffers = false, expertDiffers = false
        for variant in [JunqiVariant.open, .hidden] {
            var game = duel(variant)
            for _ in 0..<16 {
                guard let seat = game.turn else { break }
                let standard = try XCTUnwrap(game.computerMove())
                if game.computerMove(difficulty: .easy) != standard { easyDiffers = true }
                let hard = try XCTUnwrap(game.computerMove(difficulty: .hard))
                if hard != standard { hardDiffers = true }
                let expert = try XCTUnwrap(game.view(for: seat).computerMove(difficulty: .expert))
                XCTAssertEqual(expert, game.computerMove(difficulty: .expert))
                if expert != hard { expertDiffers = true }
                XCTAssertTrue(game.play(standard, by: seat))
            }
        }
        XCTAssertTrue(easyDiffers)
        XCTAssertTrue(hardDiffers)
        XCTAssertTrue(expertDiffers)
    }

    func testUltimateBeliefsUseOnlyPublicSurvivals() throws {
        var game = duel(.hidden, target: .platoon)
        let before = game.view(for: 1)
        XCTAssertNil(before.pieces[30]?.rank)
        let prior = before.possibleRanks()[30]
        XCTAssertTrue(prior.contains(.engineer))
        XCTAssertFalse(prior.contains(.mine))
        XCTAssertFalse(prior.contains(.bomb))
        XCTAssertTrue(game.play(.move(from: 30, to: 25), by: 0))
        let view = game.view(for: 1)
        let after = view.possibleRanks()
        XCTAssertEqual(after[30], [])
        XCTAssertEqual(after[25], prior.filter { $0.strength > JunqiRank.platoon.strength })
        XCTAssertNil(view.pieces[25]?.rank)
        XCTAssertEqual(try roundTrip(view).possibleRanks(), after)
        XCTAssertEqual(try XCTUnwrap(view.replay(at: 0)).possibleRanks(), before.possibleRanks())
    }

    func testUltimateSeesARailwayOpenedByARetreat() throws {
        // Hidden deal 143. The public battles identify the commander at 9.
        var game = JunqiGame(variant: .hidden)
        XCTAssertTrue(game.play(.deploy([
            .platoon, .mine, .mine, .flag, .battalion, .engineer, .mine, .commander, .bomb,
            .platoon, .regiment, .bomb, .regiment, .battalion, .platoon, .engineer, .engineer,
            .division, .brigade, .company, .division, .company, .brigade, .company, .army
        ]), by: 0))
        XCTAssertTrue(game.play(.deploy([
            .commander, .flag, .bomb, .company, .mine, .battalion, .regiment, .mine, .mine,
            .bomb, .platoon, .battalion, .brigade, .regiment, .engineer, .division, .division,
            .platoon, .army, .engineer, .brigade, .platoon, .company, .company, .engineer
        ]), by: 1))
        for (from, to) in [(50,46), (18,23), (44,38), (20,21), (34,29), (8,13), (29,24),
                           (10,11), (24,19), (12,17), (19,14), (15,20), (14,9), (4,9)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        let view = try roundTrip(game.view(for: 0))
        XCTAssertNil(view.pieces[9]?.rank)
        XCTAssertEqual(view.possibleRanks()[9], [.commander])
        XCTAssertNil(view.pieces[44])
        let retreat = JunqiMove.move(from: 39, to: 44)
        XCTAssertNotEqual(try XCTUnwrap(view.computerMove(difficulty: .ultimate)), retreat)
        XCTAssertTrue(game.play(retreat, by: 0))
        XCTAssertTrue(game.play(.move(from: 9, to: 44), by: 1))
        XCTAssertEqual(game.view(for: 1).pieces[44]?.rank, .commander)
    }

    func testUltimateDoesNotRewardAFutureRouteAfterCertainDefeat() throws {
        // Deal 2. A battalion lost on 29 and the defender moved to 34.
        var game = JunqiGame(variant: .hidden)
        XCTAssertTrue(game.play(.deploy([
            .division, .company, .company, .flag, .division, .commander, .mine, .mine, .mine,
            .platoon, .bomb, .regiment, .brigade, .company, .platoon, .bomb, .engineer,
            .engineer, .engineer, .battalion, .platoon, .regiment, .battalion, .brigade, .army
        ]), by: 0))
        XCTAssertTrue(game.play(.deploy([
            .battalion, .battalion, .platoon, .flag, .platoon, .commander, .mine, .mine, .mine,
            .bomb, .engineer, .company, .brigade, .brigade, .engineer, .division, .bomb,
            .army, .regiment, .company, .company, .division, .engineer, .platoon, .regiment
        ]), by: 1))
        for (from, to) in [(44,38), (14,13), (34,29), (18,23), (35,36), (13,18), (29,24), (9,13),
                           (50,46), (19,24), (49,48), (24,29), (41,42), (16,21), (39,29), (29,34)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        let view = try roundTrip(game.view(for: 0))
        XCTAssertEqual(view.pieces[54]?.rank, .platoon)
        XCTAssertNil(view.pieces[34]?.rank)
        let defenders = view.possibleRanks()[34]
        XCTAssertFalse(defenders.isEmpty)
        XCTAssertTrue(defenders.allSatisfy { JunqiBattle.resolve(.platoon, against: $0) == .defenderWins })
        XCTAssertNotEqual(try XCTUnwrap(view.computerMove(difficulty: .ultimate)), .move(from: 54, to: 34))
    }

    func testTeamHiddenDoesNotTreatLosingADistantPieceAsProgress() throws {
        var random = Repeatable(seed: 13)
        var game = JunqiGame(variant: .teamHidden, using: &random)
        let board = JunqiBoard(variant: .teamHidden)
        for seat in 0..<4 {
            XCTAssertTrue(game.play(.deploy(board.deployment(for: seat, using: &random)), by: seat))
        }
        for (from, to) in [(193,211), (122,123), (93,193), (148,131), (197,213), (107,112),
                           (42,59), (147,146), (264,247), (123,107), (59,75), (146,214)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        let view = try roundTrip(game.view(for: 0))
        XCTAssertEqual(view.pieces[213]?.rank, .platoon)
        XCTAssertNil(view.pieces[214]?.rank)
        let defenders = view.possibleRanks()[214]
        XCTAssertFalse(defenders.isEmpty)
        XCTAssertTrue(defenders.allSatisfy { JunqiBattle.resolve(.platoon, against: $0) == .defenderWins })
        XCTAssertNotEqual(try XCTUnwrap(view.computerMove(difficulty: .ultimate)), .move(from: 213, to: 214))
    }

    private func firstHiddenDeal() -> JunqiGame {
        var game = JunqiGame(variant: .hidden, startingSeat: 0)
        XCTAssertTrue(game.play(.deploy([
            .engineer, .division, .company, .flag, .battalion, .engineer, .mine, .mine, .army, .mine,
            .regiment, .bomb, .division, .company, .company, .regiment, .bomb, .platoon, .brigade,
            .commander, .platoon, .brigade, .battalion, .engineer, .platoon
        ]), by: 0))
        XCTAssertTrue(game.play(.deploy([
            .platoon, .flag, .mine, .platoon, .bomb, .company, .mine, .battalion, .mine, .bomb,
            .regiment, .battalion, .engineer, .army, .company, .brigade, .brigade, .division,
            .commander, .division, .company, .platoon, .regiment, .engineer, .engineer
        ]), by: 1))
        return game
    }

    func testUltimateInfersAnEngineerFromAPublicRailwayTurn() throws {
        var game = firstHiddenDeal()
        for (from, to) in [(50,46), (27,32), (55,50), (32,31), (39,38), (29,34), (53,48), (34,44),
                           (49,29), (24,29), (33,24), (26,54), (48,54), (25,54), (24,23), (19,54),
                           (23,18), (20,30), (59,54), (14,54), (38,33), (30,31), (37,36), (15,35),
                           (43,38), (35,40), (38,34), (40,41), (34,54), (10,45), (45,15), (31,33),
                           (50,20), (5,15)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        let before = game.view(for: 1)
        XCTAssertTrue(before.possibleRanks()[20].contains(.commander))
        XCTAssertTrue(game.play(.move(from: 20, to: 27), by: 0))
        let view = try roundTrip(game.view(for: 1))
        XCTAssertNil(view.pieces[27]?.rank)
        XCTAssertEqual(Set(view.possibleRanks()[27]), [.engineer])
        XCTAssertEqual(view.replay(at: 34)?.possibleRanks(), before.possibleRanks())
        XCTAssertEqual(view.computerMove(difficulty: .ultimate), .move(from: 22, to: 27))
        let duel = try XCTUnwrap(HiddenDuel(view: view, seat: 1))
        let incumbent = try XCTUnwrap(duel.choose(budget: PracticeBudget()))
        XCTAssertEqual(incumbent, .move(from: 22, to: 27))
        XCTAssertTrue(view.targets(from: 0).contains(5))
        XCTAssertFalse(duel.allowsReplacement(of: incumbent, with: .move(from: 0, to: 5)))
    }

    func testUltimateRecognizesARecaptureOnAnOccupiedSquare() throws {
        // Benchmark deal 1, after eleven moves. The defender's brigade at
        // 31 can take the regiment on 32 only after the capture from 27.
        var game = firstHiddenDeal()
        for (from, to) in [(50,46), (10,11), (55,50), (12,17), (39,38), (28,23),
                           (53,48), (22,21), (37,36), (18,13), (47,42)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        let view = game.view(for: 1)
        XCTAssertNil(view.pieces[31]?.rank)
        let capture = JunqiMove.move(from: 27, to: 32)
        let decision = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        XCTAssertNotEqual(decision, capture)
        let duel = try XCTUnwrap(HiddenDuel(view: view, seat: 1))
        XCTAssertFalse(duel.allowsReplacement(of: decision, with: capture))
        XCTAssertTrue(view.targets(from: 11).contains(10))
        XCTAssertTrue(duel.allowsReplacement(of: decision, with: .move(from: 11, to: 10)))
        XCTAssertTrue(game.play(capture, by: 1))
        XCTAssertEqual(game.view(for: 1).pieces[32]?.rank, .regiment)
        XCTAssertTrue(game.play(.move(from: 31, to: 32), by: 0))
        XCTAssertEqual(game.view(for: 0).pieces[32]?.rank, .brigade)
    }

    func testUnseenDifferencesCannotChangeViewOrAutomatedDecision() throws {
        let first = duel(.hidden, target: .platoon)
        let second = duel(.hidden, target: .commander)
        XCTAssertNotEqual(first.view(for: 1), second.view(for: 1))
        XCTAssertEqual(first.view(for: 0), second.view(for: 0))
        XCTAssertEqual(first.view(for: nil), second.view(for: nil))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        XCTAssertEqual(try encoder.encode(first.view(for: 0)), try encoder.encode(second.view(for: 0)))
        for level in BoardDifficulty.allCases {
            XCTAssertEqual(first.computerMove(difficulty: level), second.computerMove(difficulty: level))
        }
        let flipA = JunqiGame(variant: .flip, startingSeat: 0, deck: JunqiGame.flipArmy)
        let flipB = JunqiGame(variant: .flip, startingSeat: 0, deck: JunqiGame.flipArmy.reversed())
        XCTAssertEqual(flipA.view(for: 0), flipB.view(for: 0))
        for level in BoardDifficulty.allCases {
            XCTAssertEqual(flipA.computerMove(difficulty: level), flipB.computerMove(difficulty: level))
        }
    }

    func testAutomatedLegalGamesTerminateAndReplay() throws {
        for variant in JunqiVariant.allCases {
            var random = Repeatable()
            let deck = variant == .flip ? JunqiGame.flipArmy.shuffled(using: &random) : []
            var game = JunqiGame(variant: variant, startingSeat: 1, deck: deck)
            let board = JunqiBoard(variant: variant)
            while game.deploying, let turn = game.turn {
                XCTAssertTrue(game.play(.deploy(board.deployment(for: turn, using: &random)), by: turn))
            }
            let opening = game.view(for: 0)
            for _ in 0..<(variant.seatCount * JunqiGame.movesPerSeat) {
                guard let turn = game.turn else { break }
                let move = try XCTUnwrap(game.computerMove())
                guard game.play(move, by: turn) else { return XCTFail("Automated illegal move") }
            }
            XCTAssertNotNil(game.result)
            XCTAssertNil(game.computerMove())
            XCTAssertEqual(try roundTrip(game), game)
            let final = try roundTrip(game.view(for: 0))
            XCTAssertEqual(final.replay(at: 0), opening)
            XCTAssertLessThan(try JSONEncoder().encode(final).count, 128 * 1024)
        }
    }

    func testRejectsInvalidDeckAndForgedHistory() throws {
        let original = try JSONEncoder().encode(JunqiGame())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        json["actions"] = [["flip": ["_0": -20]]]
        XCTAssertThrowsError(try JSONDecoder().decode(JunqiGame.self, from: JSONSerialization.data(withJSONObject: json)))
        json["actions"] = []
        json["deck"] = []
        XCTAssertThrowsError(try JSONDecoder().decode(JunqiGame.self, from: JSONSerialization.data(withJSONObject: json)))
    }

    func testRejectsInvalidReplayAndIncorrectViewer() throws {
        var game = duel()
        XCTAssertTrue(game.play(.move(from: 30, to: 25), by: 0))
        let data = try JSONEncoder().encode(game.view(for: 0))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(json["pieces"])
        var mismatched = json
        mismatched["viewer"] = 1
        XCTAssertThrowsError(try JSONDecoder().decode(JunqiView.self, from: JSONSerialization.data(withJSONObject: mismatched)))
        var badPoint = json
        badPoint["history"] = [["event": ["moved": ["from": -3, "to": 36]], "flags": []]]
        XCTAssertThrowsError(try JSONDecoder().decode(JunqiView.self, from: JSONSerialization.data(withJSONObject: badPoint)))
    }

    func testTeamPlayersTakeACertainFlagEvenWhenAnotherArmyRevealedItsFlag() throws {
        let armies: [[JunqiRank]] = [
            [.engineer, .division, .company, .flag, .battalion, .engineer, .mine, .mine, .platoon, .mine,
             .regiment, .bomb, .division, .company, .company, .regiment, .bomb, .platoon, .brigade,
             .platoon, .army, .brigade, .battalion, .engineer, .commander],
            [.platoon, .platoon, .engineer, .flag, .platoon, .company, .mine, .mine, .mine, .company,
             .division, .brigade, .brigade, .regiment, .bomb, .bomb, .division, .battalion, .commander,
             .regiment, .company, .engineer, .army, .engineer, .battalion],
            [.battalion, .battalion, .mine, .flag, .regiment, .regiment, .company, .engineer, .mine, .mine,
             .engineer, .division, .brigade, .bomb, .platoon, .division, .company, .engineer, .platoon,
             .bomb, .brigade, .platoon, .company, .army, .commander],
            [.bomb, .brigade, .mine, .flag, .mine, .mine, .brigade, .company, .division, .platoon,
             .regiment, .company, .regiment, .engineer, .bomb, .company, .engineer, .engineer, .army,
             .battalion, .commander, .division, .platoon, .battalion, .platoon]
        ]
        for variant in [JunqiVariant.teamHidden, .teamOpen] {
            var game = JunqiGame(variant: variant)
            for (seat, army) in armies.enumerated() {
                XCTAssertTrue(game.play(.deploy(army), by: seat))
            }
            for (from, to) in [
                (193,176), (138,121), (91,108), (181,180), (176,175), (121,138), (108,107), (180,197),
                (175,174), (138,121), (107,106), (150,133), (174,173), (121,138), (106,105), (133,150),
                (173,172), (138,121), (105,104), (150,133), (172,171), (121,138), (104,103), (133,150),
                (171,170), (138,121), (103,102), (150,133), (212,211), (121,138), (102,119), (133,150)
            ] {
                XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
            }
            let view = try roundTrip(game.view(for: 0))
            XCTAssertEqual(view.pieces[135]?.rank, .flag)
            XCTAssertNil(view.pieces[153]?.rank)
            let before = try XCTUnwrap(view.replay(at: 30))
            XCTAssertEqual(Set(before.flagCandidates()[1]), [119, 153])
            XCTAssertEqual(before.flagCandidates()[3], [135])
            XCTAssertEqual(view.possibleRanks()[153], [.flag])
            for level in [BoardDifficulty.hard, .expert, .ultimate] {
                XCTAssertEqual(view.computerMove(difficulty: level), .move(from: 170, to: 153))
            }
            XCTAssertTrue(game.play(.move(from: 170, to: 153), by: 0))
            XCTAssertEqual(game.result, .win(0))
        }
    }

    func testHardAndExpertTradeToStopAnImmediateFlagCaptureInBothDuels() throws {
        let armies: [[JunqiRank]] = [
            [.mine, .battalion, .mine, .flag, .regiment, .platoon, .company, .company, .mine,
             .bomb, .engineer, .company, .brigade, .bomb, .division, .battalion, .brigade, .engineer,
             .commander, .regiment, .engineer, .army, .platoon, .platoon, .division],
            [.mine, .brigade, .mine, .flag, .division, .regiment, .mine, .engineer, .commander,
             .bomb, .platoon, .bomb, .brigade, .company, .company, .company, .platoon, .regiment,
             .engineer, .engineer, .battalion, .platoon, .division, .army, .battalion]
        ]
        let moves = [
            (45,46), (7,11), (35,36), (20,21), (47,42), (22,23), (33,38), (9,13), (34,29), (12,17),
            (29,24), (23,29), (24,23), (29,33), (32,33), (27,32), (37,32), (19,24), (23,24), (18,23),
            (24,14), (13,18), (14,13), (18,19), (13,8), (19,24), (43,48), (24,29), (32,27), (29,34),
            (27,26), (21,27), (26,25), (27,26), (25,15), (16,21), (15,10), (11,16), (10,11), (5,10),
            (11,6), (26,32), (30,15), (32,37), (15,11), (0,5), (11,6), (5,6), (42,37), (6,7),
            (40,45), (7,13), (45,35), (13,18), (35,40), (21,27), (40,45), (16,21), (45,35), (21,26),
            (35,40), (26,35), (39,34), (27,32), (31,32), (10,30), (32,30), (35,32), (36,31), (18,19),
            (31,6)
        ]
        for variant in [JunqiVariant.hidden, .open] {
            var game = JunqiGame(variant: variant)
            for (seat, army) in armies.enumerated() {
                XCTAssertTrue(game.play(.deploy(army), by: seat))
            }
            for (from, to) in moves {
                XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
            }
            let view = try roundTrip(game.view(for: 1))
            if variant == .hidden { XCTAssertNil(view.pieces[6]?.rank) }
            XCTAssertEqual(Set(view.possibleRanks()[6]), [.engineer])
            var blunder = game
            XCTAssertTrue(blunder.play(.move(from: 19, to: variant == .open ? 44 : 24), by: 1))
            XCTAssertTrue(blunder.play(.move(from: 6, to: 1), by: 0))
            XCTAssertEqual(blunder.result, .win(0))

            XCTAssertEqual(view.computerMove(difficulty: .hard), .move(from: 32, to: 6))
            let defense = try XCTUnwrap(view.computerMove(difficulty: .expert))
            XCTAssertEqual(defense, .move(from: 32, to: 6))
            XCTAssertTrue(game.play(defense, by: 1))
            XCTAssertNil(game.view(for: 1).pieces[6])
        }
    }

    func testPartnerFlagDeducedFromTheOtherHeadquartersIsDefended() throws {
        let armies: [[JunqiRank]] = [
            [.engineer, .division, .company, .flag, .battalion, .engineer, .mine, .mine, .platoon,
             .mine, .regiment, .bomb, .division, .company, .company, .regiment, .bomb, .platoon,
             .brigade, .platoon, .commander, .brigade, .battalion, .engineer, .army],
            [.platoon, .platoon, .engineer, .flag, .platoon, .company, .mine, .mine, .mine,
             .company, .division, .brigade, .brigade, .regiment, .bomb, .bomb, .division, .battalion,
             .company, .regiment, .commander, .engineer, .army, .engineer, .battalion],
            [.mine, .battalion, .mine, .flag, .mine, .regiment, .company, .engineer, .battalion,
             .regiment, .engineer, .division, .brigade, .platoon, .bomb, .bomb, .company, .engineer,
             .division, .platoon, .brigade, .platoon, .commander, .army, .company],
            [.bomb, .brigade, .mine, .flag, .mine, .mine, .brigade, .company, .division,
             .platoon, .regiment, .company, .regiment, .engineer, .bomb, .company, .engineer, .engineer,
             .army, .battalion, .platoon, .division, .platoon, .battalion, .commander]
        ]
        let moves = [
            (212,211), (138,121), (42,59), (113,112), (211,212), (107,108), (59,42), (112,95), (193,176),
            (108,91), (42,59), (95,78), (176,108), (91,74), (59,42), (78,61), (108,91), (74,57),
            (42,59), (61,44), (91,74), (57,40), (59,42), (44,27), (74,57), (40,23), (42,59),
            (27,26), (57,41), (23,24), (59,42), (26,9)
        ]
        for start in [0, 3] {
            // Rotate the whole line so the last mover can also be a practice bot.
            func point(_ p: Int) -> Int { start == 0 ? p : (16 - p % 17) * 17 + p / 17 }
            let ally = (start + 2) % 4
            for variant in [JunqiVariant.teamHidden, .teamOpen] {
                var game = JunqiGame(variant: variant, startingSeat: start)
                for army in armies {
                    XCTAssertTrue(game.play(.deploy(army), by: try XCTUnwrap(game.turn)))
                }
                for (from, to) in moves {
                    XCTAssertTrue(game.play(.move(from: point(from), to: point(to)), by: try XCTUnwrap(game.turn)))
                }
                game = try roundTrip(game)
                let view = try roundTrip(game.view(for: start))
                if variant == .teamHidden {
                    XCTAssertNil(view.pieces[point(7)]?.rank)
                    let before = try XCTUnwrap(view.replay(at: 31))
                    XCTAssertEqual(Set(before.flagCandidates()[ally]), [point(7), point(9)])
                }
                XCTAssertEqual(view.flagCandidates()[ally], [point(7)])
                XCTAssertEqual(view.possibleRanks()[point(7)], [.flag])
                let defense = JunqiMove.move(from: point(41), to: point(24))
                for level in [BoardDifficulty.expert, .ultimate] {
                    XCTAssertEqual(view.computerMove(difficulty: level), defense)
                }
                var blunder = game
                XCTAssertTrue(blunder.play(.move(from: point(212), to: point(211)), by: start))
                let enemy = (start + 1) % 4
                XCTAssertTrue(blunder.play(.move(from: point(24), to: point(7)), by: enemy))
                XCTAssertEqual(blunder.result, .win(enemy))
                XCTAssertTrue(game.play(defense, by: start))
                XCTAssertFalse(game.view(for: enemy).targets(from: point(24)).contains(point(7)))
            }
        }
    }

    func testHiddenUltimateDefendsTheFlagAgainstEveryPossibleAttackerRank() throws {
        let attacker: [JunqiRank] = [
            .mine, .flag, .mine, .mine, .bomb, .bomb, .engineer, .engineer, .engineer,
            .platoon, .platoon, .platoon, .company, .company, .company, .battalion, .battalion, .regiment,
            .regiment, .brigade, .commander, .brigade, .division, .division, .army
        ]
        let defender: [JunqiRank] = [
            .bomb, .mine, .mine, .flag, .mine, .platoon, .company, .army, .bomb,
            .engineer, .company, .company, .platoon, .battalion, .battalion, .regiment, .platoon, .regiment,
            .brigade, .engineer, .brigade, .division, .division, .commander, .engineer
        ]
        var original: JunqiView?
        for swap in [false, true] {
            var army = attacker
            // The same history can bring either a commander or an army to 6.
            if swap { army.swapAt(20, 24) }
            var game = JunqiGame(variant: .hidden)
            XCTAssertTrue(game.play(.deploy(army), by: 0))
            XCTAssertTrue(game.play(.deploy(defender), by: 1))
            for (from, to) in [
                (30,25), (15,21), (25,20), (10,11), (35,36), (11,17),
                (36,35), (6,11), (20,5), (22,23), (5,6)
            ] {
                XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
            }
            let view = try roundTrip(game.view(for: 1))
            XCTAssertNil(view.pieces[6]?.rank)
            XCTAssertTrue(view.possibleRanks()[6].contains(.commander))
            if let original {
                XCTAssertEqual(view, original)
            } else {
                original = view
                var loss = game
                XCTAssertTrue(loss.play(.move(from: 7, to: 6), by: 1))
                XCTAssertTrue(loss.play(.move(from: 6, to: 1), by: 0))
                XCTAssertEqual(loss.result, .win(0))
            }
            let defense = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
            XCTAssertEqual(defense, .move(from: 11, to: 6))
            XCTAssertTrue(game.play(defense, by: 1))
            XCTAssertNil(game.view(for: 1).pieces[6])
            XCTAssertNil(game.result)
        }
    }

    func testHiddenUltimateKeepsItsLastMobilePiece() throws {
        try checkLastMover(lastMoverDuel(blockedRegiment: false))
    }

    func testHiddenUltimateDoesNotCountARegimentTrappedByItsFlagAndMine() throws {
        let game = try lastMoverDuel(blockedRegiment: true)
        let view = game.view(for: 1)
        XCTAssertEqual(view.pieces[4]?.rank, .regiment)
        XCTAssertTrue(view.targets(from: 4).isEmpty)
        try checkLastMover(game)
    }

    func testHiddenUltimateTradesWhenVacatingTheOriginFreesARegiment() throws {
        var game = try lastMoverDuel(blockedRegiment: true)
        // Remove the mine on 9, then put our bomb there instead. An enemy
        // on 8 can take the flag on 3 unless the bomb trades.
        for (from, to) in [
            (11,7), (38,39), (7,11), (39,34), (11,7), (34,9),
            (7,9), (16,17), (9,14), (17,13), (14,9), (13,8)
        ] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)), "\(from) → \(to)")
        }
        let view = try roundTrip(game.view(for: 1))
        XCTAssertEqual(view.pieces[4]?.rank, .regiment)
        XCTAssertTrue(view.targets(from: 4).isEmpty)
        let defense = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        XCTAssertEqual(defense, .move(from: 9, to: 8))
        XCTAssertTrue(game.play(defense, by: 1))
        XCTAssertTrue(game.play(.move(from: 33, to: 32), by: 0))
        XCTAssertTrue(game.view(for: 1).targets(from: 4).contains(9))
    }

    private func lastMoverDuel(blockedRegiment: Bool) throws -> JunqiGame {
        // Benchmark deal 613 and a variation where a second unit survives.
        // Only the bomb can move after 67 plies in either case.
        var armies: [[JunqiRank]] = [
            [.army, .flag, .bomb, .mine, .company, .company, .regiment, .mine, .mine,
             .battalion, .regiment, .brigade, .division, .platoon, .engineer, .company, .engineer, .platoon,
             .bomb, .battalion, .commander, .division, .platoon, .brigade, .engineer],
            [.mine, .flag, .mine, .battalion, .company, .regiment, .regiment, .brigade, .mine,
             .engineer, .division, .battalion, .company, .bomb, .brigade, .division, .platoon, .commander,
             .bomb, .engineer, .company, .engineer, .platoon, .army, .platoon]
        ]
        var moves = [
            (30,25), (26,25), (25,20), (29,34), (20,15), (34,33), (15,10), (24,39), (10,5),
            (39,44), (5,0), (44,43), (0,1), (28,49), (49,19), (14,54), (32,27), (54,53),
            (35,5), (12,11), (5,6), (43,48), (40,5), (48,53), (5,6), (18,13), (45,5),
            (11,5), (5,6), (16,11), (50,5), (11,5), (37,38), (5,0), (41,36), (0,1),
            (47,42), (22,17), (51,46), (17,11), (36,32), (9,54), (32,8), (54,53), (42,36),
            (13,17), (46,42), (17,21), (36,32), (8,13), (42,36), (13,17), (32,27), (21,27),
            (36,32), (17,21), (32,27), (21,27), (31,32), (7,13), (32,27), (13,17), (27,23),
            (17,21), (23,17), (21,16), (17,16)
        ]
        if blockedRegiment {
            // Swap the regiment on 9 with the mine on 4. Play on the other
            // wing so that the mine and the flag on 3 keep the regiment boxed in.
            armies[1].swapAt(0, 5)
            moves.replaceSubrange(41...43, with: [(13,14), (32,14), (14,13)])
        }
        var game = JunqiGame(variant: .hidden)
        for (seat, army) in armies.enumerated() {
            XCTAssertTrue(game.play(.deploy(army), by: seat))
        }
        for (from, to) in moves {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        return try roundTrip(game)
    }

    private func checkLastMover(_ position: JunqiGame) throws {
        var game = position
        let view = try roundTrip(game.view(for: 1))
        XCTAssertEqual(view.pieces[11]?.rank, .bomb)
        XCTAssertEqual(view.possibleRanks()[16], [.division, .division, .army, .commander])
        var loss = game
        XCTAssertTrue(loss.play(.move(from: 11, to: 16), by: 1))
        XCTAssertTrue(loss.play(.move(from: 33, to: 32), by: 0))
        XCTAssertEqual(loss.result, .win(0))

        let decision = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        XCTAssertTrue(game.play(decision, by: 1))
        let reply = game.view(for: 0)
        for from in reply.board.points {
            for to in reply.targets(from: from) {
                var next = game
                XCTAssertTrue(next.play(.move(from: from, to: to), by: 0))
                XCTAssertNotEqual(next.result, .win(0), "After \(decision), \(from) → \(to) wins")
            }
        }
    }

    func testUltimateWinsByRevealingTheLastMineBeforeTheMoveLimit() throws {
        // Trade equal ranks in pairs. Seat 0's last bomb is locked in HQ.
        // If seat 1 trades its platoon for that bomb, the other player
        // takes the last flip instead and wins by immobilizing seat 1.
        let board = JunqiBoard(variant: .flip)
        let homes = board.home(for: 0) + board.home(for: 1)
        var pieces: [Int: JunqiPiece] = [:]
        pieces[0] = .init(owner: 1, rank: .platoon)
        pieces[1] = .init(owner: 0, rank: .bomb)
        pieces[3] = .init(owner: 1, rank: .flag)
        pieces[56] = .init(owner: 0, rank: .flag)
        for p in [16, 18, 58] { pieces[p] = .init(owner: 1, rank: .mine) }
        for p in [45, 49, 59] { pieces[p] = .init(owner: 0, rank: .mine) }
        let pairs = [(7,2), (9,4), (5,6), (15,10), (19,14), (25,20), (27,22), (29,24),
                     (37,32), (26,28), (35,30), (31,33), (39,34), (41,40), (43,44),
                     (51,52), (53,54), (55,50), (8,12), (57,47)]
        var ranks = JunqiRank.armySet.filter(\.mobile)
        ranks.remove(at: try XCTUnwrap(ranks.firstIndex(of: .platoon)))
        for (i, pair) in pairs.enumerated() {
            let owner = i >= 18 ? 1 : 1 - i % 2
            pieces[pair.0] = .init(owner: owner, rank: ranks[i])
            pieces[pair.1] = .init(owner: 1 - owner, rank: i == 0 ? .platoon : ranks[i])
        }
        let deck = try homes.map { try XCTUnwrap(pieces[$0]) }
        var game = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        for p in homes where p != 16 {
            XCTAssertTrue(game.play(.flip(p), by: try XCTUnwrap(game.turn)))
        }
        for (from, to) in pairs.dropLast(2) + [(8,7), (12,7), (57,52), (47,52)] {
            XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
        }
        game = try roundTrip(game)
        let view = try roundTrip(game.view(for: 1))
        XCTAssertEqual(view.moveCount, 71)
        XCTAssertEqual(view.unflippedRanks(for: 0), [])
        XCTAssertEqual(view.unflippedRanks(for: 1), [.mine])
        var loss = game
        XCTAssertTrue(loss.play(.move(from: 0, to: 1), by: 1))
        XCTAssertTrue(loss.play(.flip(16), by: 0))
        XCTAssertEqual(loss.result, .win(0))
        let decision = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        XCTAssertEqual(decision, .flip(16))
        XCTAssertTrue(game.play(decision, by: 1))
        XCTAssertEqual(game.result, .win(1))
    }

    private func flipWithTwoTurnsLeft(atZero rankAtZero: JunqiRank) throws -> JunqiGame {
        let board = JunqiBoard(variant: .flip)
        let points = board.home(for: 0) + board.home(for: 1)
        let visible: [(Int, Int, JunqiRank)] = [
            (0, 0, rankAtZero), (5, 1, .engineer), (10, 0, .bomb),
            (15, 1, .army), (34, 0, .commander), (29, 1, .division)
        ]
        var deck = JunqiGame.flipArmy
        for (point, owner, rank) in visible {
            let i = try XCTUnwrap(points.firstIndex(of: point))
            let j = try XCTUnwrap(deck.firstIndex(of: .init(owner: owner, rank: rank)))
            deck.swapAt(i, j)
        }
        var game = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        for (point, _, _) in visible {
            XCTAssertTrue(game.play(.flip(point), by: try XCTUnwrap(game.turn)))
        }
        for _ in 0..<58 {
            for (from, to) in [(34,38), (15,11), (38,34), (11,15)] {
                XCTAssertTrue(game.play(.move(from: from, to: to), by: try XCTUnwrap(game.turn)))
            }
        }
        XCTAssertEqual(game.moveCount, 238)
        return try roundTrip(game)
    }

    func testFlipUltimateKeepsACertainDrawInsteadOfRevealingAHiddenFlag() throws {
        var game = try flipWithTwoTurnsLeft(atZero: .mine)
        // The opponent also has a safe move one turn earlier. A flip
        // there could uncover an attacker or a flag before the last turn.
        let earlier = try XCTUnwrap(game.view(for: 1).replay(at: 237))
        guard case .move = earlier.computerMove(difficulty: .ultimate) else {
            return XCTFail("Prefer the visible continuation with three turns left")
        }
        let view = game.view(for: 0)
        XCTAssertTrue(view.unflippedRanks(for: 0).contains(.flag))
        let defense = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        guard case .move = defense else { return XCTFail("A visible move guarantees a draw") }
        XCTAssertTrue(game.play(defense, by: 0))
        let reply = game.view(for: 1)
        for point in reply.board.points {
            var moves = reply.targets(from: point).map { JunqiMove.move(from: point, to: $0) }
            if reply.canFlip(point) { moves.append(.flip(point)) }
            for move in moves {
                var end = game
                XCTAssertTrue(end.play(move, by: 1))
                XCTAssertEqual(end.result, .draw)
            }
        }
    }

    func testFlipUltimateSavesTheDrawButStillTakesAFlagOnTheLastPly() throws {
        var game = try flipWithTwoTurnsLeft(atZero: .flag)
        let defense = try XCTUnwrap(game.computerMove(difficulty: .ultimate))
        XCTAssertEqual(defense, .move(from: 10, to: 5))
        var trap = game
        XCTAssertTrue(trap.play(.move(from: 34, to: 29), by: 0))
        let win = try XCTUnwrap(trap.computerMove(difficulty: .ultimate))
        XCTAssertTrue(trap.play(win, by: 1))
        XCTAssertEqual(trap.result, .win(1))
        XCTAssertTrue(game.play(defense, by: 0))
        XCTAssertTrue(game.play(try XCTUnwrap(game.computerMove(difficulty: .ultimate)), by: 1))
        XCTAssertEqual(game.result, .draw)
    }

    func testDrawLimitAndReplayKeepTurnAndPrivateRanks() throws {
        var game = duel()
        let steps: [JunqiMove] = [
            .move(from: 30, to: 36), .move(from: 29, to: 23),
            .move(from: 36, to: 30), .move(from: 23, to: 29),
        ]
        for index in 0..<(2 * JunqiGame.movesPerSeat) {
            XCTAssertTrue(game.play(steps[index % steps.count], by: index % 2))
        }
        XCTAssertEqual(game.result, .draw)
        let view = try roundTrip(game.view(for: 1))
        let penultimate = try XCTUnwrap(view.replay(at: view.moveCount - 1))
        XCTAssertNil(penultimate.result)
        XCTAssertEqual(penultimate.turn, 1)
        XCTAssertEqual(penultimate.pieces[30], JunqiPiece(owner: 0, rank: nil))
        XCTAssertEqual(penultimate, try roundTrip(penultimate))
        XCTAssertLessThan(try JSONEncoder().encode(view).count, 128 * 1024)
    }

    func testTeamRecoveryKeepsReplayPrivateForEveryRole() throws {
        for variant in [JunqiVariant.teamHidden, .teamOpen] {
            var rng = Repeatable()
            var game = JunqiGame(variant: variant, startingSeat: 3)
            let board = JunqiBoard(variant: variant)
            for seat in [3, 0, 1, 2] {
                XCTAssertTrue(game.play(.deploy(board.deployment(for: seat, using: &rng)), by: seat))
            }
            let players: [Int?] = [0, 1, 2, 3, nil]
            let before = players.map { game.view(for: $0) }
            for seat in [3, 0, 1, 2] {
                XCTAssertTrue(game.play(try XCTUnwrap(game.computerMove()), by: seat))
            }
            let restored = try roundTrip(game)
            for (index, player) in players.enumerated() {
                let view = try roundTrip(restored.view(for: player))
                XCTAssertEqual(view, game.view(for: player))
                XCTAssertEqual(view.replay(at: 0), before[index])
                for piece in view.pieces.compactMap({ $0 }) where piece.rank != nil && piece.rank != .flag {
                    let owner = try XCTUnwrap(piece.owner)
                    XCTAssertTrue(player == owner || (variant == .teamOpen && player == (owner + 2) % 4))
                }
            }
        }
    }
}
