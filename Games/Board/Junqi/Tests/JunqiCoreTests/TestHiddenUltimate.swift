import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class HiddenUltimateTests: XCTestCase {
    // A new deadline for each call, independent of iOS power and heat.
    private var nominal: PracticeBudget { PracticeBudget(thermalState: .nominal, lowPower: false) }

    private func opening(_ variant: JunqiVariant = .hidden, start: Int = 0, swap: Bool = false) throws -> JunqiGame {
        var rng = Repeatable()
        var host = JunqiGame(variant: variant, startingSeat: start, using: &rng)
        let board = JunqiBoard(variant: variant)
        while let actor = host.turn, host.deploying {
            var army = board.deployment(for: actor, using: &rng)
            if swap && actor != start { army.swapAt(1, 3) }
            XCTAssertTrue(host.play(.deploy(army), by: actor))
        }
        return host
    }

    func testOnlyActorCanSearchAndSwappingUnknownHeadquartersChangesNothing() throws {
        for variant in JunqiVariant.allCases where variant != .hidden {
            XCTAssertNil(HiddenUltimate(view: try opening(variant).view(for: 0)))
        }
        XCTAssertNil(HiddenUltimate(view: JunqiGame(variant: .hidden).view(for: 0)))
        for seat in 0..<2 {
            var host = try opening(start: seat)
            let other = try opening(start: seat, swap: true)
            XCTAssertNotEqual(host.view(for: 1 - seat), other.view(for: 1 - seat))
            XCTAssertNil(HiddenUltimate(view: host.view(for: nil)))
            XCTAssertNil(HiddenUltimate(view: host.view(for: 1 - seat)))
            let view = host.view(for: seat)
            let restored = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(other.view(for: seat)))
            XCTAssertEqual(restored, view)
            var a = Repeatable(), b = a
            let first = try XCTUnwrap(HiddenUltimate(view: view)?.choose(using: &a, budget: nominal))
            let second = try XCTUnwrap(HiddenUltimate(view: restored)?.choose(using: &b, budget: nominal))
            XCTAssertEqual(first, second)
            XCTAssertEqual(first.completedDeals, 24)
            XCTAssertTrue(host.play(first.move, by: seat))
        }
    }

    func testInterruptedComparisonKeepsLastCompleteDecision() throws {
        let view = try opening().view(for: 0)
        let policy = try XCTUnwrap(HiddenUltimate(view: view))
        func choose(_ limit: Int) throws -> HiddenUltimate.Decision {
            var rng = Repeatable()
            return try XCTUnwrap(policy.choose(using: &rng, budget: nominal, maxTransitions: limit))
        }
        let full = try choose(.max)
        XCTAssertEqual(full.completedDeals, 24)
        let prior = try XCTUnwrap(HiddenDuel(view: view, seat: 0)?.choose(budget: nominal))
        for limit in [0, 1, full.transitions / 2, full.transitions - 1] {
            let partial = try choose(limit)
            XCTAssertEqual(partial.move, prior)
            XCTAssertEqual(partial.completedDeals, 0)
            XCTAssertEqual(partial.transitions, limit)
        }
        XCTAssertEqual(try choose(full.transitions), full)
        for heat in [ProcessInfo.ThermalState.nominal, .serious, .critical] {
            var rng = Repeatable()
            let budget = PracticeBudget(thermalState: heat, lowPower: heat == .nominal)
            let limited = try XCTUnwrap(policy.choose(using: &rng, budget: budget))
            XCTAssertEqual(limited.completedDeals, 16)
            XCTAssertLessThan(limited.transitions, full.transitions)
        }
    }

    func testExpiryAndCancellationDuringSampling() async throws {
        struct Interruptible: RandomNumberGenerator {
            var stream = Repeatable()
            mutating func next() -> UInt64 {
                withUnsafeCurrentTask { $0?.cancel() }
                return stream.next()
            }
        }
        let view = try opening().view(for: 0)
        let policy = try XCTUnwrap(HiddenUltimate(view: view))
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        var rng = Repeatable()
        let decision = try XCTUnwrap(policy.choose(using: &rng, budget: expired))
        XCTAssertEqual(decision.move, HiddenDuel(view: view, seat: 0)?.choose(budget: nominal))
        XCTAssertEqual(decision.transitions, 0)
        XCTAssertEqual(rng.seed, Repeatable().seed)
        let (result, cancelled) = await Task.detached {
            var random = Interruptible()
            let answer = policy.choose(using: &random)
            return (answer, Task.isCancelled)
        }.value
        XCTAssertTrue(cancelled)
        XCTAssertNil(result)
    }

    func testActivityFollowsSurvivorsWithoutLearningDefenderRanks() throws {
        var view = try opening().view(for: 0)
        let enemy = view.board.home(for: 1)
        let own = view.board.home(for: 0)
        let empty = try XCTUnwrap(view.board.camps.first)
        // Exercise the public event reducer independently of move generation.
        view.append(.init(event: .moved(from: enemy[24], to: empty, battle: nil)))
        XCTAssertEqual(view.activity(of: 1).map(\.intensity), [1])
        view.append(.init(event: .moved(from: own[22], to: empty, battle: .defenderWins)))
        XCTAssertEqual(view.activity(of: 1).map(\.intensity), [1])
        view.append(.init(event: .moved(from: empty, to: own[21], battle: .attackerWins)))
        XCTAssertEqual(view.activity(of: 1).map(\.position), [own[21]])
        XCTAssertEqual(view.activity(of: 1).map(\.intensity), [2])
        view.append(.init(event: .moved(from: own[20], to: own[21], battle: .bothRemoved)))
        XCTAssertTrue(view.activity(of: 1).isEmpty)
    }
}
