import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class FlipUltimateTests: XCTestCase {
    private let board = JunqiBoard(variant: .flip)

    func testOnlyActiveFlipViewsCanCreatePositions() throws {
        for variant in JunqiVariant.allCases {
            var game = JunqiGame(variant: variant, startingSeat: 1)
            XCTAssertNil(FlipPosition(view: game.view(for: nil)))
            XCTAssertNil(FlipUltimate(view: game.view(for: 0)))
            XCTAssertEqual(FlipUltimate(view: game.view(for: 1)) != nil, variant == .flip)
            XCTAssertTrue(game.play(.resign, by: 1))
            XCTAssertNil(FlipPosition(view: game.view(for: 1)))
            XCTAssertNil(FlipUltimate(view: game.view(for: nil)))
        }
    }

    func testEveryCardAtEveryStationKeepsTheCorrectInventory() throws {
        let view = JunqiGame(variant: .flip).view(for: 0)
        let root = try XCTUnwrap(FlipPosition(view: view))
        XCTAssertEqual(root.count, 50)
        XCTAssertEqual(root.outcomes.count, 24)
        let deck = JunqiSimulator.flipArmy
        let points = board.home(for: 0) + board.home(for: 1)
        for (i, p) in points.enumerated() {
            for outcome in root.outcomes {
                var cards = deck
                XCTAssertEqual(outcome.copies, cards.filter { $0 == outcome.piece }.count)
                cards.swapAt(i, try XCTUnwrap(cards.firstIndex(of: outcome.piece)))
                var host = JunqiGame(variant: .flip, startingSeat: 0, deck: cards)
                XCTAssertEqual(host.view(for: 0), view)
                XCTAssertTrue(host.play(.flip(p), by: 0))
                let child = try XCTUnwrap(root.playing(.flip(p), revealing: outcome.piece))
                XCTAssertEqual(child.view, host.view(for: 1))
                XCTAssertEqual(child.count, 49)
                XCTAssertEqual(child.outcomes.first { $0.piece == outcome.piece }?.copies ?? 0, outcome.copies - 1)
                XCTAssertEqual(child.outcomes, FlipPosition(view: child.view)?.outcomes)
                XCTAssertNil(child.playing(.flip(p), revealing: outcome.piece))
            }
        }
        XCTAssertEqual(root.view, view)
        XCTAssertNil(root.playing(.flip(0)))
        XCTAssertNil(root.playing(.flip(-1), revealing: deck[0]))
        XCTAssertNil(root.playing(.flip(0), revealing: JunqiPiece(owner: nil, rank: nil)))
        XCTAssertNil(root.playing(.resign))
    }

    func testIfBothRevealedPiecesDisappearNeitherReturnsToTheDraw() throws {
        let points = board.home(for: 0) + board.home(for: 1)
        var cards = JunqiSimulator.flipArmy
        var root = try XCTUnwrap(FlipPosition(view: JunqiGame(variant: .flip).view(for: 0)))
        for (seat, point) in [(0, 30), (1, 25)] {
            let piece = JunqiPiece(owner: seat, rank: .commander)
            cards.swapAt(try XCTUnwrap(points.firstIndex(of: point)), try XCTUnwrap(cards.firstIndex(of: piece)))
            root = try XCTUnwrap(root.playing(.flip(point), revealing: piece))
        }
        let trade = JunqiMove.move(from: 30, to: 25)
        XCTAssertNil(root.playing(trade, revealing: cards[0]))
        let after = try XCTUnwrap(root.playing(trade))
        XCTAssertEqual(after.count, 48)
        XCTAssertTrue(after.view.pieces.compactMap { $0?.rank }.isEmpty)
        XCTAssertFalse(after.outcomes.contains { $0.piece.rank == .commander })
        XCTAssertNil(after.playing(.flip(0), revealing: JunqiPiece(owner: 0, rank: .commander)))
        let rebuilt = try XCTUnwrap(FlipPosition(view: after.view))
        XCTAssertEqual(rebuilt.view, after.view)
        XCTAssertEqual(rebuilt.outcomes, after.outcomes)
        let policy = try XCTUnwrap(FlipUltimate(view: after.view))
        let expected = try XCTUnwrap(policy.choose())
        for swap in [false, true] {
            if swap { cards.swapAt(0, 1) }
            var game = JunqiGame(variant: .flip, startingSeat: 0, deck: cards)
            XCTAssertTrue(game.play(.flip(30), by: 0))
            XCTAssertTrue(game.play(.flip(25), by: 1))
            XCTAssertTrue(game.play(trade, by: 0))
            XCTAssertEqual(game.view(for: 1), after.view)
            XCTAssertEqual(FlipUltimate(view: game.view(for: 1))?.choose(), expected)
        }
    }

    func testConsecutiveRevealsDrawWithoutReplacementAndLeaveTheOtherBranchesUntouched() throws {
        let points = board.home(for: 0) + board.home(for: 1)
        let start = try XCTUnwrap(FlipPosition(view: JunqiGame(variant: .flip).view(for: 0)))
        let deck = JunqiSimulator.flipArmy
        for first in start.outcomes {
            let child = try XCTUnwrap(start.playing(.flip(points[0]), revealing: first.piece))
            var cards = deck
            cards.swapAt(0, try XCTUnwrap(cards.firstIndex(of: first.piece)))
            for second in start.outcomes {
                let branch = child.playing(.flip(points[1]), revealing: second.piece)
                guard let slot = cards.dropFirst().firstIndex(of: second.piece) else {
                    XCTAssertNil(branch)
                    continue
                }
                var actual = cards
                actual.swapAt(1, slot)
                var host = JunqiGame(variant: .flip, startingSeat: 0, deck: actual)
                XCTAssertTrue(host.play(.flip(points[0]), by: 0))
                XCTAssertTrue(host.play(.flip(points[1]), by: 1))
                let expected = try XCTUnwrap(FlipPosition(view: host.view(for: 0)))
                XCTAssertEqual(branch?.view, expected.view)
                XCTAssertEqual(branch?.outcomes, expected.outcomes)
                XCTAssertEqual(branch?.count, 48)
            }
            XCTAssertEqual(child.count, 49)
            XCTAssertTrue(child.view.canFlip(points[1]))
        }
        XCTAssertEqual(start.count, 50)
    }

    func testOpeningComparesUnknownCardsBeforeCommittingAReveal() throws {
        let view = JunqiGame(variant: .flip).view(for: 0)
        let policy = try XCTUnwrap(FlipUltimate(view: view))
        let initial = try XCTUnwrap(policy.choose(stopAfter: 0))
        XCTAssertEqual(initial.revealBranches, 50 * 24)
        XCTAssertEqual(initial.transitions, initial.revealBranches)
        XCTAssertEqual(initial.completedDepth, 0)
        let partial = try XCTUnwrap(policy.choose(stopAfter: initial.transitions + 23))
        XCTAssertEqual(partial.transitions, initial.transitions + 23)
        XCTAssertEqual(partial.completedDepth, 0)
        XCTAssertEqual(partial.move, initial.move)
        let full = try XCTUnwrap(policy.choose())
        XCTAssertEqual(full.completedDepth, 2)
        XCTAssertEqual(full.revealBranches, initial.revealBranches)
        XCTAssertEqual(policy.choose(), full)
        let interrupted = try XCTUnwrap(policy.choose(stopAfter: full.transitions - 1))
        XCTAssertEqual(interrupted.completedDepth, 1)
        let critical = PracticeBudget(thermalState: .critical, lowPower: false)
        XCTAssertEqual(policy.choose(budget: critical), initial)
    }

    func testRaceWeighsASingleBadDrawAgainstTheOnlyImmediateApproach() throws {
        var root = try XCTUnwrap(FlipPosition(view: JunqiGame(variant: .flip).view(for: 0)))
        for (p, rank) in [(0, JunqiRank.flag), (10, .platoon)] {
            root = try XCTUnwrap(root.playing(.flip(p), revealing: JunqiPiece(owner: 1, rank: rank)))
        }
        let policy = try XCTUnwrap(FlipUltimate(view: root.view))
        let action = try XCTUnwrap(policy.choose()?.move)
        XCTAssertEqual(action, .flip(5))
        let bad = try XCTUnwrap(root.playing(action, revealing: JunqiPiece(owner: 0, rank: .flag)))
        XCTAssertEqual(bad.playing(.move(from: 10, to: 5))?.view.result, .win(1))
        let good = try XCTUnwrap(root.playing(action, revealing: JunqiPiece(owner: 0, rank: .army)))
        let after = try XCTUnwrap(good.playing(.move(from: 10, to: 5)))
        XCTAssertEqual(after.playing(.move(from: 5, to: 0))?.view.result, .win(0))
    }

    func testExpiredDeadlineKeepsAFlagDefenseAndCancellationReturnsNothing() async throws {
        var root = try XCTUnwrap(FlipPosition(view: JunqiGame(variant: .flip).view(for: 0)))
        for (p, owner, rank) in [(0, 0, JunqiRank.flag), (5, 1, .commander), (10, 0, .bomb), (15, 1, .army)] {
            root = try XCTUnwrap(root.playing(.flip(p), revealing: JunqiPiece(owner: owner, rank: rank)))
        }
        let policy = try XCTUnwrap(FlipUltimate(view: root.view))
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        let decision = try XCTUnwrap(policy.choose(budget: expired))
        XCTAssertEqual(decision.move, .move(from: 10, to: 5))
        XCTAssertEqual(decision.completedDepth, 0)
        let cancelled = await Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return policy.choose()
        }.value
        XCTAssertNil(cancelled)
    }
}
