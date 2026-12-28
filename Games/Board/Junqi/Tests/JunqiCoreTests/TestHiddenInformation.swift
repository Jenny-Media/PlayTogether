import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class HiddenInformationTests: XCTestCase {
    private let army: [JunqiRank] = [
        .engineer, .flag, .mine, .mine, .mine, .brigade, .bomb, .bomb, .battalion, .company,
        .engineer, .battalion, .regiment, .company, .platoon, .regiment, .army,
        .brigade, .division, .division, .commander, .company, .engineer, .platoon, .platoon,
    ]

    private func game(_ variant: JunqiVariant, start: Int = 0,
                      swaps: [(Int, Int, Int)] = []) throws -> JunqiGame {
        var g = JunqiGame(variant: variant, startingSeat: start)
        while g.deploying {
            let seat = try XCTUnwrap(g.turn)
            var layout = army
            for (owner, i, j) in swaps where owner == seat { layout.swapAt(i, j) }
            XCTAssertTrue(g.play(.deploy(layout), by: seat))
        }
        return g
    }

    func testOnlyActingSeatsInConcealedDeploymentGamesCanSample() throws {
        for mode in JunqiVariant.allCases {
            let initial = JunqiGame(variant: mode)
            XCTAssertNil(HiddenInformation(view: initial.view(for: 0)))
            var live = try game(mode)
            XCTAssertNil(HiddenInformation(view: live.view(for: nil)))
            XCTAssertNil(HiddenInformation(view: live.view(for: 1)))
            let model = HiddenInformation(view: live.view(for: 0))
            XCTAssertEqual(model != nil, mode != .flip && mode != .open)
            XCTAssertTrue(live.play(.resign, by: 0))
            XCTAssertNil(HiddenInformation(view: live.view(for: 0)))
        }
    }

    func testConcealedSwapsLeaveSeededSamplesUnchangedAtEveryStartingSeat() throws {
        for mode in [JunqiVariant.hidden, .teamHidden, .teamOpen] {
            for start in 0..<mode.seatCount {
                let enemy = (start + 1) % mode.seatCount
                let view = try game(mode, start: start).view(for: start)
                let other = try game(mode, start: start, swaps: [(enemy, 1, 3)]).view(for: start)
                XCTAssertEqual(view, other)
                let copy = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(other))
                let model = try XCTUnwrap(HiddenInformation(view: view))
                let replay = try XCTUnwrap(HiddenInformation(view: copy))
                var a = Repeatable(), b = Repeatable()
                var locations = Set<Int>()
                for _ in 0..<12 {
                    let branch = try XCTUnwrap(model.sample(using: &a))
                    XCTAssertEqual(branch, replay.sample(using: &b))
                    XCTAssertEqual(branch.view(for: start), view)
                    let ranks = branch.view(for: enemy).pieces
                    locations.insert(try XCTUnwrap(ranks.firstIndex(of: .init(owner: enemy, rank: .flag))))
                }
                XCTAssertEqual(locations, Set([1, 3].map { view.board.home(for: enemy)[$0] }))
            }
        }
    }

    func testConcealedCasualtiesRemainCorrelatedAfterBothLeaveTheBoard() throws {
        // The two front stations cannot start with bombs. Both pieces
        // disappeared without disclosing flags, so their ranks were equal
        // and neither was a commander. Seat 2 may or may not see partner 0.
        for mode in [JunqiVariant.teamHidden, .teamOpen] {
            var g = try game(mode, swaps: [(0,20,24)])
            XCTAssertTrue(g.play(.move(from: 193, to: 176), by: 0))
            XCTAssertTrue(g.play(.move(from: 175, to: 176), by: 1))
            let view = g.view(for: 2)
            let model = try XCTUnwrap(HiddenInformation(view: view))
            var rng = Repeatable()
            if mode == .teamHidden { XCTAssertNil(model.sample(using: &rng, nodeLimit: 1)) }
            var seen = Set<JunqiRank>()
            for _ in 0..<24 {
                let world = try XCTUnwrap(model.sample(using: &rng))
                XCTAssertEqual(world.view(for: 2), view)
                let first = try XCTUnwrap(world.view(for: 0).replay(at: 0)?.pieces[193]?.rank)
                let second = try XCTUnwrap(world.view(for: 1).replay(at: 0)?.pieces[175]?.rank)
                XCTAssertEqual(first, second)
                XCTAssertNotEqual(first, .commander)
                XCTAssertNil(world.view(for: 2).pieces[176])
                seen.insert(first)
            }
            if mode == .teamOpen { XCTAssertEqual(seen, [.platoon]) }
            else { XCTAssertGreaterThan(seen.count, 1) }
        }
    }

    func testCommanderDisclosuresAndEngineerDetoursConstrainSampledOpenings() throws {
        var g = try game(.teamHidden, swaps: [(1,20,24), (1,1,3)])
        XCTAssertTrue(g.play(.move(from: 193, to: 176), by: 0))
        XCTAssertTrue(g.play(.move(from: 175, to: 176), by: 1))
        let observed = g.view(for: 2)
        XCTAssertEqual(observed.pieces.compactMap { $0?.rank == .flag ? $0?.owner : nil }.sorted(), [0,1,2])
        let trade = try XCTUnwrap(HiddenInformation(view: observed))

        var other = try game(.teamHidden, swaps: [(0,20,22)])
        XCTAssertTrue(other.play(.move(from: 193, to: 144), by: 0))
        let turn = try XCTUnwrap(HiddenInformation(view: other.view(for: 1)))
        var rng = Repeatable()
        for _ in 0..<8 {
            let sample = try XCTUnwrap(trade.sample(using: &rng))
            XCTAssertEqual(sample.view(for: 2), observed)
            XCTAssertEqual(sample.view(for: 0).replay(at: 0)?.pieces[193]?.rank, .commander)
            XCTAssertEqual(sample.view(for: 1).replay(at: 0)?.pieces[175]?.rank, .commander)
            XCTAssertEqual(sample.view(for: 1).pieces[153]?.rank, .flag)
            let detour = try XCTUnwrap(turn.sample(using: &rng))
            XCTAssertEqual(detour.view(for: 0).pieces[144]?.rank, .engineer)
        }
    }

    func testImpossibleMovementAndExhaustionNeverReturnPartialDeals() throws {
        var view = try game(.hidden).view(for: 1)
        // Shape-valid public event, impossible even for a turning engineer.
        view.append(JunqiStep(event: .moved(from: 30, to: 11, battle: nil)))
        var rng = Repeatable()
        XCTAssertNil(HiddenInformation(view: view)?.sample(using: &rng))

        let live = try game(.teamHidden).view(for: 0)
        let model = try XCTUnwrap(HiddenInformation(view: live))
        XCTAssertNil(model.sample(using: &rng, nodeLimit: 0))
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        XCTAssertNil(model.sample(using: &rng, budget: expired))
        XCTAssertNotNil(model.sample(using: &rng))
    }

    func testCancelledTaskDoesNotReturnAWorld() async throws {
        let view = try game(.hidden).view(for: 0)
        let result = await Task.detached {
            var rng = Repeatable()
            let model = HiddenInformation(view: view)
            withUnsafeCurrentTask { $0?.cancel() }
            return model?.sample(using: &rng)
        }.value
        XCTAssertNil(result)
    }
}
