@testable import BoardKit
import XCTest

final class TacticalSearchTests: XCTestCase {
    // Both attractive moves lose to the same quiet reply. The defense makes
    // that reply illegal. A one-ply search sees only the material gain.
    private struct Trap: TacticalBoard {
        enum Move { case first, second, defense, quiet, mate, draw }
        let canDraw: Bool
        var position = [Move]()
        var inCheck: Bool { false }
        var evaluation: Int { position.first == .defense ? -1 : -2 }
        var result: Int? {
            switch position.last {
            case .mate: -1
            case .quiet, .draw: 0
            default: nil
            }
        }

        func moves(capturesOnly: Bool) -> [Move] {
            if capturesOnly || result != nil { return [] }
            if position.isEmpty {
                return canDraw ? [.first, .second, .defense, .draw] : [.first, .second, .defense]
            }
            return position.first == .defense ? [.quiet] : [.quiet, .mate]
        }

        func priority(_ move: Move) -> Int { 0 }
        mutating func make(_ move: Move) {
            XCTAssertTrue(moves(capturesOnly: false).contains(move))
            position.append(move)
        }
        mutating func unmake() { position.removeLast() }
    }

    // These counts already describe the effective limit. Start a fresh
    // deadline for every search without applying the host's power state.
    private var nominal: PracticeBudget { PracticeBudget(thermalState: .nominal, lowPower: false) }

    func testEarlierDeadlineWinsWithoutExtendingThePracticeBudget() {
        let past = ContinuousClock.now.advanced(by: .seconds(-10))
        let future = ContinuousClock.now.advanced(by: .seconds(60))
        let expired = PracticeBudget(thermalState: .nominal, lowPower: false, start: past)
        var shortened = TacticalSearch(Trap(canDraw: false), nodes: 100, budget: nominal, deadline: past)
        var limited = TacticalSearch(Trap(canDraw: false), nodes: 100, budget: expired, deadline: future)
        var normal = TacticalSearch(Trap(canDraw: false), nodes: 100, budget: nominal, deadline: future)
        XCTAssertEqual(shortened.choose(), .first)
        XCTAssertEqual(limited.choose(), .first)
        XCTAssertEqual(normal.choose(), .defense)
    }

    func testPowerReductionIsAppliedOnce() {
        let lowPower = PracticeBudget(thermalState: .nominal, lowPower: true)
        var search = TacticalSearch(Trap(canDraw: false), nodes: 10, budget: lowPower)
        // Five nodes pick .second, two pick .first and ten pick .defense.
        XCTAssertEqual(search.choose(), .second)
    }

    func testIncompleteScreeningDiscardsOnlyProvenLosses() {
        // Three roots and two replies refute the first move. The sixth
        // node must try the same threat before the quiet reply on the second.
        var five = TacticalSearch(Trap(canDraw: false), nodes: 5, budget: nominal)
        XCTAssertEqual(five.choose(), .second)
        var six = TacticalSearch(Trap(canDraw: false), nodes: 6, budget: nominal)
        XCTAssertEqual(six.choose(), .defense)
    }

    func testKnownDrawSurvivesInterruptedReplyCheck() {
        var search = TacticalSearch(Trap(canDraw: true), nodes: 5, budget: nominal)
        XCTAssertEqual(search.choose(), .draw)
    }

    func testPartialSearchCannotReplaceVerifiedDefenseWithQuietMate() {
        for nodes in 7...24 {
            var search = TacticalSearch(Trap(canDraw: false), nodes: nodes, budget: nominal)
            XCTAssertEqual(search.choose(), .defense, "\(nodes) nodes")
        }
    }
}
