import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class OpenUltimateTests: XCTestCase {
    private func opening(_ variant: JunqiVariant = .open, start: Int = 0) throws -> JunqiGame {
        var rng = Repeatable()
        var host = JunqiGame(variant: variant, startingSeat: start, using: &rng)
        let board = JunqiBoard(variant: variant)
        while host.deploying {
            let actor = try XCTUnwrap(host.turn)
            let army = board.deployment(for: actor, using: &rng)
            XCTAssertTrue(host.play(.deploy(army), by: actor))
        }
        return host
    }

    func testOnlyTheActiveOpenSeatCanSearch() throws {
        XCTAssertNil(OpenUltimate(view: JunqiGame(variant: .open).view(for: 0)))
        for variant in [JunqiVariant.hidden, .teamHidden, .teamOpen, .flip] {
            let view = try opening(variant).view(for: 0)
            XCTAssertNil(OpenUltimate(view: view))
            XCTAssertNil(view.openSimulation())
        }
        var game = try opening()
        for seat in [1, nil] as [Int?] {
            let view = game.view(for: seat)
            XCTAssertNil(OpenUltimate(view: view))
            XCTAssertNil(view.openSimulation())
        }
        XCTAssertTrue(game.play(.resign, by: 0))
        XCTAssertNil(game.view(for: 1).openSimulation())
        XCTAssertNil(OpenUltimate(view: game.view(for: 1)))
    }

    func testReconstructionUsesDeploymentOrderAndPublicHistory() throws {
        for start in 0..<2 {
            var host = try opening(start: start)
            var rng = Repeatable()
            for _ in 0..<40 {
                guard let seat = host.turn else { break }
                let view = host.view(for: seat)
                let restored = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(view))
                var position = try XCTUnwrap(restored.openSimulation())
                let move = try XCTUnwrap(position.legalPlays.randomElement(using: &rng))
                XCTAssertTrue(position.play(move, by: seat))
                XCTAssertTrue(host.play(move, by: seat))
                for viewer in [0, 1, nil] as [Int?] {
                    XCTAssertEqual(position.view(for: viewer), host.view(for: viewer))
                }
            }
        }
    }

    func testPartialIterationsKeepThePreviousMove() throws {
        let view = try opening().view(for: 0)
        let policy = try XCTUnwrap(OpenUltimate(view: view))
        let full = try XCTUnwrap(policy.choose())
        XCTAssertTrue(full.checkedSafety)
        XCTAssertGreaterThanOrEqual(full.completedDepth, 2)
        // Locate the first completed iteration without fixing a node
        // count, then stop at both ends of the next partial iteration.
        func firstLimit(for depth: Int) throws -> Int {
            var lower = 0, upper = full.transitions
            while lower + 1 < upper {
                let middle = (lower + upper) / 2
                let result = try XCTUnwrap(policy.choose(stopAfter: middle))
                if result.completedDepth >= depth { upper = middle } else { lower = middle }
            }
            return upper
        }
        let first = try firstLimit(for: 1)
        let second = try firstLimit(for: 2)
        XCTAssertGreaterThan(second, first + 1)
        let choice = try XCTUnwrap(policy.choose(stopAfter: first))
        for limit in [first, first + 1, second - 1] {
            let result = try XCTUnwrap(policy.choose(stopAfter: limit))
            XCTAssertTrue(result.checkedSafety)
            XCTAssertEqual(result.move, choice.move)
            XCTAssertEqual(result.transitions, limit)
            XCTAssertEqual(result.completedDepth, 1)
        }
        XCTAssertEqual(policy.choose(stopAfter: second)?.completedDepth, 2)
    }

    func testFallbackUsesStaticEvaluationWhenPracticeExpertWouldSearch() throws {
        var game = try opening()
        for _ in 0..<40 {
            let seat = try XCTUnwrap(game.turn)
            let view = game.view(for: seat)
            let scored = try XCTUnwrap(view.positionalMove(difficulty: .expert))
            if scored != view.computerMove(difficulty: .expert) {
                XCTAssertEqual(try XCTUnwrap(OpenUltimate(view: view)).fallback, scored)
                return
            }
            XCTAssertTrue(game.play(try XCTUnwrap(view.computerMove()), by: seat))
        }
        XCTFail("Expected an Open position where search changes the static move")
    }

    func testBudgetExpiryAndCancellation() async throws {
        let view = try opening(start: 1).view(for: 1)
        let policy = try XCTUnwrap(OpenUltimate(view: view))
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        let result = try XCTUnwrap(policy.choose(budget: expired))
        XCTAssertGreaterThan(result.transitions, 0)
        XCTAssertLessThanOrEqual(result.transitions, 4_096)
        XCTAssertEqual(result.completedDepth, 0)
        XCTAssertFalse(result.checkedSafety)
        XCTAssertEqual(policy.choose(stopAfter: 0), result)
        let answer = await Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return policy.choose()
        }.value
        XCTAssertNil(answer)
    }
}
