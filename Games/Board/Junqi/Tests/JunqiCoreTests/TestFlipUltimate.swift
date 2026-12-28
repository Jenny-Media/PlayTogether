import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class FlipUltimateTests: XCTestCase {
    private let board = JunqiBoard(variant: .flip)
    private var nominal: PracticeBudget { PracticeBudget(thermalState: .nominal, lowPower: false) }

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
        let expected = try XCTUnwrap(policy.choose(budget: nominal))
        for swap in [false, true] {
            if swap { cards.swapAt(0, 1) }
            var game = JunqiGame(variant: .flip, startingSeat: 0, deck: cards)
            XCTAssertTrue(game.play(.flip(30), by: 0))
            XCTAssertTrue(game.play(.flip(25), by: 1))
            XCTAssertTrue(game.play(trade, by: 0))
            XCTAssertEqual(game.view(for: 1), after.view)
            XCTAssertEqual(FlipUltimate(view: game.view(for: 1))?.choose(budget: nominal), expected)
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
        let initial = try XCTUnwrap(policy.choose(budget: nominal, stopAfter: 0))
        XCTAssertEqual(initial.revealBranches, 50 * 24)
        XCTAssertEqual(initial.transitions, initial.revealBranches)
        XCTAssertEqual(initial.completedDepth, 0)
        let partial = try XCTUnwrap(policy.choose(budget: nominal, stopAfter: initial.transitions + 23))
        XCTAssertEqual(partial.transitions, initial.transitions + 23)
        XCTAssertEqual(partial.completedDepth, 0)
        XCTAssertEqual(partial.move, initial.move)
        let full = try XCTUnwrap(policy.choose(budget: nominal))
        XCTAssertEqual(full.completedDepth, 2)
        XCTAssertEqual(full.revealBranches, initial.revealBranches)
        XCTAssertEqual(policy.choose(budget: nominal), full)
        let interrupted = try XCTUnwrap(policy.choose(budget: nominal, stopAfter: full.transitions - 1))
        XCTAssertEqual(interrupted.completedDepth, 1)
        for heat in [ProcessInfo.ThermalState.serious, .critical] {
            XCTAssertEqual(policy.choose(budget: PracticeBudget(thermalState: heat, lowPower: false)), initial)
        }
    }

    func testRaceWeighsASingleBadDrawAgainstTheOnlyImmediateApproach() throws {
        var root = try XCTUnwrap(FlipPosition(view: JunqiGame(variant: .flip).view(for: 0)))
        for (p, rank) in [(0, JunqiRank.flag), (10, .platoon)] {
            root = try XCTUnwrap(root.playing(.flip(p), revealing: JunqiPiece(owner: 1, rank: rank)))
        }
        let policy = try XCTUnwrap(FlipUltimate(view: root.view))
        let action = try XCTUnwrap(policy.choose(budget: nominal)?.move)
        XCTAssertEqual(action, .flip(5))
        let bad = try XCTUnwrap(root.playing(action, revealing: JunqiPiece(owner: 0, rank: .flag)))
        XCTAssertEqual(bad.playing(.move(from: 10, to: 5))?.view.result, .win(1))
        let good = try XCTUnwrap(root.playing(action, revealing: JunqiPiece(owner: 0, rank: .army)))
        let after = try XCTUnwrap(good.playing(.move(from: 10, to: 5)))
        XCTAssertEqual(after.playing(.move(from: 5, to: 0))?.view.result, .win(0))
    }

    func testLastThreePliesPreserveADrawWhenTheCommanderCanStopEveryAttacker() throws {
        var root = try XCTUnwrap(FlipPosition(view: JunqiGame(variant: .flip).view(for: 0)))
        let shown: [(Int, Int, JunqiRank)] = [
            (0, 0, .flag), (10, 0, .commander), (34, 1, .army), (15, 0, .army), (29, 0, .division)
        ]
        for (point, owner, rank) in shown {
            root = try XCTUnwrap(root.playing(.flip(point), revealing: JunqiPiece(owner: owner, rank: rank)))
        }
        for _ in 0..<58 {
            for (from, to) in [(34, 38), (15, 11), (38, 34), (11, 15)] {
                root = try XCTUnwrap(root.playing(.move(from: from, to: to)))
            }
        }
        XCTAssertEqual(root.view.moveCount, 237)
        var losses = 0
        for outcome in root.outcomes {
            let after = try XCTUnwrap(root.playing(.flip(5), revealing: outcome.piece))
            let defense = outcome.piece.owner == 1 ? JunqiMove.move(from: 10, to: 5) : .move(from: 15, to: 11)
            let end = try XCTUnwrap(after.playing(defense))
            if end.view.result == .win(0) {
                losses += outcome.copies
            } else {
                // At least two cards remain, so only a flag capture could win now.
                XCTAssertNil(end.view.result)
                XCTAssertFalse(end.moves.contains { move in
                    if case .move(_, 0) = move { return true }
                    return false
                })
            }
        }
        XCTAssertEqual(losses, 1)
        let policy = try XCTUnwrap(FlipUltimate(view: root.view))
        for heat in [ProcessInfo.ThermalState.nominal, .serious, .critical] {
            for cutoff in [0, Int.max] {
                let budget = PracticeBudget(thermalState: heat, lowPower: false)
                let action = try XCTUnwrap(policy.choose(budget: budget, stopAfter: cutoff)?.move)
                // The only possible loss on the opponent's turn is capturing
                // our newly uncovered flag. Even that draw must be safe.
                var card: JunqiPiece?
                if case .flip = action { card = JunqiPiece(owner: 1, rank: .flag) }
                let child = try XCTUnwrap(root.playing(action, revealing: card))
                for move in child.moves {
                    guard case .move = move else { continue }
                    XCTAssertNotEqual(try XCTUnwrap(child.playing(move)).view.result, .win(0))
                }
            }
        }
    }

    func testFourPlyDefenseFollowsTheAttackOnEitherFlankDespiteTheSameRepetition() throws {
        let cards = """
        1army 1division 0commander 1brigade 1mine 0division 1regiment 1regiment 0engineer 1battalion
        1company 0bomb 1mine 1company 1platoon 0army 1platoon 1engineer 1engineer 1engineer
        1division 1platoon 0division 1brigade 1bomb 0company 0brigade 0brigade 1bomb 1flag
        1commander 0company 0mine 0company 1mine 0mine 0flag 0mine 0regiment 0battalion
        0regiment 0battalion 0platoon 0platoon 0platoon 1battalion 0engineer 0engineer 1company 0bomb
        """
        let deck = cards.split(whereSeparator: { $0.isWhitespace }).map {
            JunqiPiece(owner: Int($0.prefix(1)), rank: JunqiRank(rawValue: String($0.dropFirst())))
        }
        try checkFlank(deck, commander: 9, camp: 13, losing: .move(from: 16, to: 11))
        var reversed = deck
        reversed.swapAt(30, 34) // Exchange the commander at 9 with the mine at 5.
        reversed.swapAt(2, 12)
        try checkFlank(reversed, commander: 5, camp: 11, losing: .move(from: 18, to: 13))
    }

    private func checkFlank(_ deck: [JunqiPiece], commander: Int, camp: Int, losing: JunqiMove) throws {
        var game = try XCTUnwrap(JunqiSimulator(variant: .flip, startingSeat: 0, deck: deck))
        func play(_ move: JunqiMove) throws {
            let seat = try XCTUnwrap(game.turn)
            XCTAssertTrue(game.play(move, by: seat))
        }
        for point in board.home(for: 0) + board.home(for: 1) { try play(.flip(point)) }
        for (p, t) in [(19, 23), (40, 36), (15, 21), (36, 40), (22, 17), (40, 36)] {
            try play(.move(from: p, to: t))
        }
        for _ in 0..<45 {
            for (p, t) in [(16, 11), (36, 40), (11, 16), (40, 36)] {
                try play(.move(from: p, to: t))
            }
        }
        XCTAssertEqual(game.moveCount, 236)
        let policy = try XCTUnwrap(FlipUltimate(view: game.view(for: 0)))
        var verified = [JunqiMove]()
        for heat in [ProcessInfo.ThermalState.nominal, .serious, .critical] {
            for limit in [0, Int.max] {
                let budget = PracticeBudget(thermalState: heat, lowPower: false)
                let answer = try XCTUnwrap(policy.choose(budget: budget, stopAfter: limit))
                guard !verified.contains(answer.move) else { continue }
                verified.append(answer.move)
                var defended = game
                XCTAssertTrue(defended.play(answer.move, by: 0))
                for attack in defended.legalPlays {
                    var next = defended
                    XCTAssertTrue(next.play(attack, by: 1))
                    XCTAssertNil(next.result)
                    let defense = try XCTUnwrap(FlipUltimate(view: next.view(for: 0))?.choose(budget: nominal))
                    XCTAssertTrue(next.play(defense.move, by: 0))
                    for last in next.legalPlays {
                        var end = next
                        XCTAssertTrue(end.play(last, by: 1))
                        XCTAssertEqual(end.result, .draw)
                    }
                }
            }
        }
        // The misplaced defense lets the commander shelter in camp.
        // No remaining reply prevents the capture on the final ply.
        try play(losing)
        try play(.move(from: commander, to: camp))
        XCTAssertEqual(game.legalPlays.count, 49)
        for reply in game.legalPlays {
            var branch = game
            XCTAssertTrue(branch.play(reply, by: 0))
            XCTAssertTrue(branch.play(.move(from: camp, to: 12), by: 1))
            XCTAssertEqual(branch.result, .win(1))
        }
    }

    func testMandatoryPassCanExhaustEvenTheNominalAllowance() throws {
        var mobile = (0...1).map { _ in Array(JunqiRank.armySet.filter(\.mobile).reversed()) }
        let points = board.home(for: 0) + board.home(for: 1)
        let deck = points.map { point -> JunqiPiece in
            let owner = point % 2
            let rank: JunqiRank
            switch point {
            case 1, 58: rank = .flag
            case 0, 2, 6, 57, 59, 53: rank = .mine
            default: rank = mobile[owner].removeLast()
            }
            return JunqiPiece(owner: owner, rank: rank)
        }
        var game = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        for point in points { XCTAssertTrue(game.play(.flip(point), by: try XCTUnwrap(game.turn))) }
        let policy = try XCTUnwrap(FlipUltimate(view: game.view(for: 0)))
        let initial = try XCTUnwrap(policy.choose(budget: nominal, stopAfter: 0))
        XCTAssertGreaterThan(initial.transitions, 4_800)
        XCTAssertEqual(initial.completedDepth, 0)
        XCTAssertEqual(policy.choose(budget: nominal), initial)
        XCTAssertEqual(policy.choose(budget: PracticeBudget(thermalState: .critical, lowPower: false)), initial)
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
