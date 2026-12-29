import XCTest
@testable import JunqiCore

final class HiddenDuelTests: XCTestCase {
    func testOnlyOneLastEngineerCanAvoidAWinningReply() throws {
        var domains = HiddenArmy.initial
        let engineer = HiddenArmy.mask { $0 == .engineer }
        domains[10] = engineer
        domains[11] = engineer
        let other = Set(JunqiRank.armySet.filter { $0 != .engineer })
        let threats = [(point: 12, ranks: other), (point: 13, ranks: other)]
        let slots = Array(domains.indices)
        let army = HiddenArmy(slots: slots, allowed: try XCTUnwrap(HiddenArmy.support(domains)))
        XCTAssertTrue(army.canAvoid([threats[0]]))
        XCTAssertTrue(army.canAvoid([threats[1]]))
        XCTAssertFalse(army.canAvoid(threats))

        domains[11] = HiddenArmy.initial[11]
        let uncertain = HiddenArmy(slots: slots, allowed: try XCTUnwrap(HiddenArmy.support(domains)))
        XCTAssertTrue(uncertain.canAvoid(threats))
    }

    func testDeploymentSupportMatchesEverySmallAssignment() {
        // Compare the cycle-based filter with brute force on every 3x3
        // assignment problem, including unsatisfiable inventories.
        for a: UInt32 in 0...7 {
            for b: UInt32 in 0...7 {
                for c: UInt32 in 0...7 {
                    let domains = [a, b, c]
                    var expected = [UInt32](repeating: 0, count: 3)
                    for i: UInt32 in [1, 2, 4] where a & i != 0 {
                        for j: UInt32 in [1, 2, 4] where j != i && b & j != 0 {
                            let k = 7 ^ i ^ j
                            if c & k == 0 { continue }
                            expected[0] |= i
                            expected[1] |= j
                            expected[2] |= k
                        }
                    }
                    XCTAssertEqual(HiddenArmy.support(domains), expected[0] == 0 ? nil : expected)
                }
            }
        }
    }

    func testTwoPiecesAccountForBothSeniorRanks() {
        // Neither piece's identity is certain, but the remaining two
        // slots cannot use either senior rank.
        XCTAssertEqual(HiddenArmy.support([3, 3, 15, 15]), [3, 3, 12, 12])
    }

    func testHypotheticalBattleConstrainsTheOtherPiecesWithoutChangingTheView() throws {
        var generator = Seeded()
        var game = JunqiGame(variant: .hidden)
        let board = JunqiBoard(variant: .hidden)
        for seat in 0...1 {
            XCTAssertTrue(game.play(.deploy(board.deployment(for: seat, using: &generator)), by: seat))
        }
        let view = game.view(for: 0)
        let army = try XCTUnwrap(view.hiddenArmy())
        // A front-line defender cannot be a mine. Only the commander
        // beats an army outright. It cannot also be on the other flank.
        let branch = army.after(.defenderWins, attacking: 25, with: .army)
        XCTAssertEqual(branch.options[25], [.commander])
        XCTAssertFalse(branch.options[29].contains(.commander))
        XCTAssertTrue(army.options[29].contains(.commander))
        XCTAssertEqual(game.view(for: 0), view)
        XCTAssertEqual(army.blockadeValue(at: [25], victory: 100), 0)
        XCTAssertEqual(army.blockadeValue(at: [5, 6, 7, 8], victory: 100), 0)
    }

    func testBlockadeNeedsOneAssignmentCoveringEveryExit() throws {
        let mine = HiddenArmy.mask { $0 == .mine }
        var domains = HiddenArmy.initial
        domains[0] = mine
        domains[2] = mine
        let army = HiddenArmy(slots: Array(domains.indices), allowed: try XCTUnwrap(HiddenArmy.support(domains)))
        XCTAssertTrue(army.canBlockade(at: []))
        XCTAssertTrue(army.canBlockade(at: [0, 2, 4]))
        XCTAssertTrue(army.canBlockade(at: [5]))
        XCTAssertFalse(army.canBlockade(at: [4, 5]))
        XCTAssertFalse(army.canBlockade(at: [10]))
    }

    func testPublicDeductionsNeverExcludeRealRanksDuringPlay() throws {
        var generator = Seeded()
        for opener in [0, 1] {
            var game = JunqiGame(variant: .hidden, startingSeat: opener)
            for seat in [opener, 1 - opener] {
                let army = JunqiBoard(variant: .hidden).deployment(for: seat, using: &generator)
                XCTAssertTrue(game.play(.deploy(army), by: seat))
            }
            while let seat = game.turn {
                let view = game.view(for: seat)
                let army = try XCTUnwrap(view.hiddenArmy())
                // Only the test oracle reads the other player's ranks.
                let opponent = game.view(for: 1 - seat)
                for p in view.board.points where view.pieces[p]?.owner == 1 - seat {
                    let actual = try XCTUnwrap(opponent.pieces[p]?.rank)
                    XCTAssertTrue(army.options[p].contains(actual), "point \(p) at ply \(game.moveCount)")
                }
                let move = try XCTUnwrap(view.computerMove(difficulty: .expert))
                XCTAssertTrue(game.play(move, by: seat))
            }
        }
    }

    private struct Seeded: RandomNumberGenerator {
        var state: UInt64 = 109
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }
}
