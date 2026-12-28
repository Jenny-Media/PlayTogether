import XCTest
@testable import JunqiCore

final class JunqiSimulatorTests: XCTestCase {
    private let army: [JunqiRank] = [
        .engineer, .flag, .mine, .mine, .mine, .brigade, .bomb, .bomb, .battalion, .company,
        .engineer, .battalion, .regiment, .company, .platoon, .regiment, .army,
        .brigade, .division, .division, .commander, .company, .engineer, .platoon, .platoon,
    ]

    func testRejectsIncompleteAndImpossibleDeals() {
        let deck = JunqiSimulator.flipArmy
        var duplicate = deck
        duplicate[0] = duplicate[1]
        for cards in [[], Array(deck.dropLast()), deck + [deck[0]], duplicate] {
            XCTAssertNil(JunqiSimulator(variant: .flip, startingSeat: 0, deck: cards))
        }
        XCTAssertNil(JunqiSimulator(variant: .open, startingSeat: 0, deck: deck))
        XCTAssertNil(JunqiSimulator(variant: .hidden, startingSeat: -1))
        XCTAssertNil(JunqiSimulator(variant: .teamOpen, startingSeat: 4))
    }

    func testRejectedActionsAreAtomicAndResignationEndsEveryBranch() throws {
        for mode in JunqiVariant.allCases {
            let deck = mode == .flip ? JunqiSimulator.flipArmy : []
            let last = mode.seatCount - 1
            var branch = try XCTUnwrap(JunqiSimulator(variant: mode, startingSeat: last, deck: deck))
            let parent = branch
            XCTAssertFalse(branch.play(.deploy([]), by: last))
            XCTAssertFalse(branch.play(.flip(Int.min), by: last))
            XCTAssertFalse(branch.play(.move(from: -1, to: Int.max), by: last))
            XCTAssertFalse(branch.play(.resign, by: 0))
            XCTAssertEqual(branch, parent)
            XCTAssertTrue(branch.play(.resign, by: last))
            XCTAssertEqual(branch.result, .win(0))
            XCTAssertNil(branch.turn)
            XCTAssertTrue(branch.legalPlays.isEmpty)
            let ended = branch
            XCTAssertFalse(branch.play(.resign, by: 0))
            XCTAssertFalse(branch.play(.flip(0), by: 0))
            XCTAssertFalse(branch.play(.deploy(army), by: 0))
            XCTAssertEqual(branch, ended)
            XCTAssertEqual(parent.turn, last)
            XCTAssertNil(parent.result)
        }
    }

    func testProposedArmiesMustMatchExactlyWhatTheViewerSaw() throws {
        for mode in [JunqiVariant.hidden, .open, .teamHidden, .teamOpen] {
            var sim = try XCTUnwrap(JunqiSimulator(variant: mode, startingSeat: 1))
            let layouts = Array(repeating: army, count: mode.seatCount)
            XCTAssertNil(sim.view(for: 1).simulation(armies: layouts))
            for (offset, ranks) in layouts.enumerated() {
                XCTAssertTrue(sim.legalPlays.isEmpty)
                XCTAssertTrue(sim.play(.deploy(ranks), by: (offset + 1) % mode.seatCount))
            }
            let view = sim.view(for: 1)
            XCTAssertEqual(view.simulation(armies: layouts), sim)
            XCTAssertNil(view.simulation(armies: Array(layouts.dropLast())))
            for offset in layouts.indices {
                var proposed = layouts
                proposed[offset].swapAt(11, 12)
                let known = mode == .open || offset == 0 || (mode == .teamOpen && offset == 2)
                let alternative = view.simulation(armies: proposed)
                if known {
                    XCTAssertNil(alternative)
                } else {
                    let other = try XCTUnwrap(alternative)
                    XCTAssertNotEqual(other, sim)
                    XCTAssertEqual(other.view(for: 1), view)
                    XCTAssertEqual(other.legalPlays, sim.legalPlays)
                }
            }
        }
    }

    func testEqualCombatOutcomesWithDifferentDisclosuresAreDistinct() throws {
        var defender = army
        defender.swapAt(20, 24) // Opposing commander on 25.
        let layouts = [army, defender]
        var sim = try XCTUnwrap(JunqiSimulator(variant: .hidden, startingSeat: 0))
        for (seat, ranks) in layouts.enumerated() {
            XCTAssertTrue(sim.play(.deploy(ranks), by: seat))
        }
        let root = sim.view(for: 0)
        // Trade two army generals instead of commanders. Both positions end with the
        // same casualties by square, but only the commanders reveal flags.
        var other = layouts
        other[0].swapAt(20, 16)
        other[1].swapAt(24, 16)
        let spectator = sim.view(for: nil)
        var alternate = try XCTUnwrap(spectator.simulation(armies: other))
        let attack = JunqiMove.move(from: 30, to: 25)
        XCTAssertTrue(sim.play(attack, by: 0))
        XCTAssertTrue(alternate.play(attack, by: 0))
        let revealed = sim.view(for: nil)
        let quiet = alternate.view(for: nil)
        XCTAssertEqual(revealed.lastMove, .moved(from: 30, to: 25, battle: .bothRemoved))
        XCTAssertEqual(revealed.lastMove, quiet.lastMove)
        XCTAssertEqual(revealed.pieces.compactMap { $0?.rank }, [.flag, .flag])
        XCTAssertTrue(quiet.pieces.compactMap { $0?.rank }.isEmpty)
        XCTAssertNil(revealed.simulation(armies: other))
        XCTAssertNil(quiet.simulation(armies: layouts))
        XCTAssertEqual(revealed.simulation(armies: layouts), sim)
        XCTAssertEqual(sim.view(for: 0).replay(at: 0), root)
        XCTAssertFalse(sim.legalPlays.contains(attack))
    }

    func testFlipBranchesUseOnlyRevealsAndKeepCoveredFlagsSecret() throws {
        let board = JunqiBoard(variant: .flip)
        let points = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiSimulator.flipArmy
        for (seat, p) in [30, 25].enumerated() {
            let index = try XCTUnwrap(points.firstIndex(of: p))
            let commander = try XCTUnwrap(deck.firstIndex(of: .init(owner: seat, rank: .commander)))
            deck.swapAt(index, commander)
        }
        var sim = try XCTUnwrap(JunqiSimulator(variant: .flip, startingSeat: 0, deck: deck))
        XCTAssertEqual(sim.legalPlays.count, 50)
        let opening = sim.view(for: 0)
        var swapped = deck
        swapped.swapAt(try XCTUnwrap(points.firstIndex(of: 30)), try XCTUnwrap(points.firstIndex(of: 25)))
        let other = try XCTUnwrap(opening.simulation(deck: swapped))
        XCTAssertEqual(other.view(for: 0), opening)
        XCTAssertTrue(sim.play(.flip(30), by: 0))
        XCTAssertNil(sim.view(for: 1).simulation(deck: swapped))
        XCTAssertFalse(sim.play(.flip(30), by: 1))
        var blocked = sim
        XCTAssertTrue(blocked.play(.flip(20), by: 1))
        XCTAssertEqual(blocked.view(for: 0).pieces[20]?.owner, 1)
        let before = blocked
        for target in [25, 20] { // A covered piece blocks both capture and rail travel.
            let action = JunqiMove.move(from: 30, to: target)
            XCTAssertFalse(blocked.legalPlays.contains(action))
            XCTAssertFalse(blocked.play(action, by: 0))
        }
        XCTAssertEqual(blocked, before)
        XCTAssertTrue(sim.play(.flip(25), by: 1))
        XCTAssertTrue(sim.play(.move(from: 30, to: 25), by: 0))
        XCTAssertEqual(sim.legalPlays.count, 48)
        let view = sim.view(for: 1)
        XCTAssertTrue(view.pieces.compactMap { $0?.rank }.isEmpty)
        XCTAssertNil(view.simulation(deck: swapped)) // Both revealed pieces have since disappeared.
        XCTAssertEqual(view.simulation(deck: deck), sim)
        XCTAssertEqual(sim.view(for: 0).replay(at: 0), opening)
    }
}
