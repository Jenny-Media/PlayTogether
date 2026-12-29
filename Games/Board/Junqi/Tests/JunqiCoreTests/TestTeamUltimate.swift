import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class TeamUltimateTests: XCTestCase {
    private func opening(_ variant: JunqiVariant = .teamHidden, start: Int = 0,
                         swapHiddenFlags: Bool = false, swapPartner: Bool = false) throws -> JunqiGame {
        var random = Repeatable()
        var game = JunqiGame(variant: variant, startingSeat: start, using: &random)
        let board = JunqiBoard(variant: variant)
        while game.deploying {
            let seat = try XCTUnwrap(game.turn)
            var ranks = board.deployment(for: seat, using: &random)
            let enemy = seat % 2 != start % 2
            let partner = seat == (start + 2) % 4
            if swapHiddenFlags && (enemy || (partner && variant == .teamHidden)) || swapPartner && partner {
                ranks.swapAt(1, 3)
            }
            XCTAssertTrue(game.play(.deploy(ranks), by: seat))
        }
        return game
    }

    func testReplyModelsRequireAPlayingSeatAndDoNotReadOtherArmies() throws {
        let unready = JunqiGame(variant: .teamHidden)
        XCTAssertTrue(TeamReply.moves(in: unready.view(for: 0), model: .partner).isEmpty)
        XCTAssertTrue(TeamReply.moves(in: try opening(.hidden).view(for: 0), model: .opponent).isEmpty)
        var differences = 0
        for seat in 0..<4 {
            let game = try opening(start: seat)
            let changed = try opening(start: seat, swapHiddenFlags: true)
            let view = game.view(for: seat)
            let same = changed.view(for: seat)
            XCTAssertEqual(view, same)
            XCTAssertTrue(TeamReply.moves(in: game.view(for: nil), model: .opponent).isEmpty)
            XCTAssertTrue(TeamReply.moves(in: game.view(for: (seat + 1) % 4), model: .partner).isEmpty)
            XCTAssertEqual(TeamReply.moves(in: view, model: nil).first, view.positionalMove(difficulty: .expert))
            let position = try XCTUnwrap(TeamReply.Position(view))
            for model in [TeamReply.partner, .opponent] {
                let result = try XCTUnwrap(TeamReply.moves(in: view, model: model).first)
                XCTAssertEqual(TeamReply.moves(in: same, model: model), [result])
                var host = game
                XCTAssertTrue(host.play(result, by: seat))
                // Compare the SIMD ranking with an independent wide accumulator.
                var high = Int64.min, expected: JunqiMove?
                let weights = model.weights
                for p in view.board.points {
                    for t in view.targets(from: p) {
                        let features = position.features(from: p, to: t)
                        var score: Int64 = 0
                        for i in 0..<32 { score += Int64(features[i]) * Int64(weights[i]) }
                        XCTAssertNotNil(Int32(exactly: score))
                        if score > high { high = score; expected = .move(from: p, to: t) }
                    }
                }
                XCTAssertEqual(result, expected)
            }
            if TeamReply.moves(in: view, model: .partner) != TeamReply.moves(in: view, model: .opponent) {
                differences += 1
            }
        }
        XCTAssertGreaterThan(differences, 0)
    }

    func testEmergencyReplyUsesStaticScoringWhenPracticeExpertWouldSearch() throws {
        for variant in [JunqiVariant.teamHidden, .teamOpen] {
            var game = try opening(variant)
            var checked = false
            while let seat = game.turn {
                let view = game.view(for: seat)
                if view.canUseSearchBudget(at: .expert) {
                    let scored = try XCTUnwrap(view.positionalMove(difficulty: .expert))
                    if scored != view.computerMove(difficulty: .expert) {
                        XCTAssertEqual(TeamReply.moves(in: view, model: nil), [scored])
                        checked = true
                        break
                    }
                }
                let move = try XCTUnwrap(game.computerMove())
                guard game.play(move, by: seat) else { return XCTFail("Illegal team move") }
            }
            XCTAssertTrue(checked, "Missing late-game distinction for \(variant)")
        }
    }

    func testRoutesRespectRailBendsAndHeadquarters() {
        // Isolate the geometry on an empty board. The west HQ at 119
        // has one road to the rail at 120. An engineer can reach that
        // rail from the south front in a single move through the center.
        let empty = JunqiView(variant: .teamHidden, startingSeat: 0)
        let engineer = TeamRoutes.costs(empty, seat: 0, goals: [119], rank: .engineer)
        let regular = TeamRoutes.costs(empty, seat: 0, goals: [119], rank: .division)
        XCTAssertEqual(engineer[119], 0)
        XCTAssertEqual(regular[120], 100)
        XCTAssertEqual(engineer[193], 200)
        XCTAssertGreaterThan(regular[193], engineer[193])
        XCTAssertEqual(engineer[153], 1_500, "The decoy HQ cannot be a through route")
    }

    func testRoutesRespectAlliesAndOccupiedCamps() throws {
        var game = try opening()
        XCTAssertTrue(game.play(.move(from: 193, to: 211), by: 0))
        let view = game.view(for: 1)
        let flags = view.flagCandidates()
        let cost = TeamRoutes.costs(view, seat: 1, goals: flags[0], rank: .engineer)
        XCTAssertEqual(cost[211], 1_500, "Even an enemy camp is safe while occupied")
        for ally in [1, 3] {
            for p in view.board.home(for: ally) {
                XCTAssertEqual(cost[p], 1_500)
            }
        }
        XCTAssertLessThan(cost[264], 1_500, "An ordinary enemy station can be attacked")
    }

    func testDefenseModeUsesPublicOccupancyAcrossAllSeats() throws {
        var game = try opening()
        for _ in 0..<100 {
            let mover = try XCTUnwrap(game.turn)
            let publicChoice = TeamRoutes.needsDefense(game.view(for: nil))
            if game.moveCount == 0 { XCTAssertFalse(publicChoice) }
            for seat in 0..<4 {
                XCTAssertEqual(TeamRoutes.needsDefense(game.view(for: seat)), publicChoice)
            }
            if publicChoice { return }
            let move = try XCTUnwrap(game.view(for: mover).computerMove(difficulty: .expert))
            XCTAssertTrue(game.play(move, by: mover))
        }
        XCTFail("Expected the attack to reach a headquarters")
    }

    func testOnlyActiveTeamPlayersCanSearch() throws {
        for variant in JunqiVariant.allCases {
            XCTAssertNil(TeamUltimate(view: JunqiGame(variant: variant).view(for: 0)))
            var game = try opening(variant)
            XCTAssertNil(TeamUltimate(view: game.view(for: nil)))
            XCTAssertNil(TeamUltimate(view: game.view(for: 1)))
            XCTAssertEqual(TeamUltimate(view: game.view(for: 0)) != nil, variant.seatCount == 4)
            XCTAssertTrue(game.play(.resign, by: 0))
            XCTAssertNil(TeamUltimate(view: game.view(for: 0)))
        }
    }

    func testSameResultsAfterSwappingBothOpponentsAndPartner() throws {
        for seat in 0..<4 {
            let game = try opening(start: seat)
            let swap = try opening(start: seat, swapHiddenFlags: true)
            XCTAssertNotEqual(game, swap)
            let view = game.view(for: seat)
            let copy = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(swap.view(for: seat)))
            XCTAssertEqual(view, copy)
            let a = try XCTUnwrap(TeamUltimate(view: view))
            let b = try XCTUnwrap(TeamUltimate(view: copy))
            var x = Repeatable(seed: 318), y = x
            let limit = view.board.points.reduce(0) { $0 + view.targets(from: $1).count } * 8
            let result = try XCTUnwrap(a.choose(using: &x, maxTransitions: limit))
            XCTAssertEqual(result.completedDeals, 2)
            XCTAssertTrue(result.usedComparison)
            XCTAssertEqual(b.choose(using: &y, maxTransitions: limit), result)
            var child = game, other = swap
            XCTAssertTrue(child.play(result.move, by: seat))
            XCTAssertTrue(other.play(result.move, by: seat))
        }
    }

    func testTeamOpenKeepsThePartnerFixedAndIgnoresConcealedSwaps() throws {
        for seat in 0..<4 {
            let partner = (seat + 2) % 4
            let game = try opening(.teamOpen, start: seat)
            let changed = try opening(.teamOpen, start: seat, swapHiddenFlags: true)
            let visible = try opening(.teamOpen, start: seat, swapPartner: true)
            let view = game.view(for: seat)
            let other = changed.view(for: seat)
            XCTAssertNotEqual(game, changed)
            XCTAssertEqual(view, other)
            XCTAssertNotEqual(view.flagCandidates()[partner], visible.view(for: seat).flagCandidates()[partner])
            for host in [game, visible] {
                let actor = host.view(for: seat)
                let model = try XCTUnwrap(HiddenInformation(view: actor))
                var random = Repeatable()
                XCTAssertEqual(actor.flagCandidates()[partner].count, 1)
                for _ in 0..<4 {
                    let world = try XCTUnwrap(model.sample(using: &random))
                    XCTAssertEqual(world.view(for: partner), host.view(for: partner))
                    XCTAssertEqual(world.view(for: seat), actor)
                }
                XCTAssertNil(model.sample(using: &random, partnerFlagAt: actor.flagCandidates()[partner].first))
            }
            let policy = try XCTUnwrap(TeamUltimate(view: view))
            let alternate = try XCTUnwrap(TeamUltimate(view: other))
            var x = Repeatable(), y = x
            // At the opening no player can win in one rotation. With
            // only one possible partner flag, one sample is complete.
            let work = view.board.points.reduce(0) { $0 + view.targets(from: $1).count } * 4
            let answer = try XCTUnwrap(policy.choose(using: &x, maxTransitions: work))
            XCTAssertEqual(answer.completedDeals, 1)
            XCTAssertTrue(answer.usedComparison)
            XCTAssertEqual(answer.transitions, work)
            XCTAssertEqual(alternate.choose(using: &y, maxTransitions: work), answer)
        }
    }

    func testStratifiedDealsKeepThePublicHistoryAndRequestedPartnerFlag() throws {
        for seat in 0..<4 {
            let view = try opening(start: seat).view(for: seat)
            let partner = (seat + 2) % 4
            let model = try XCTUnwrap(HiddenInformation(view: view))
            let locations = view.flagCandidates()
            XCTAssertEqual(locations[partner].count, 2)
            var rng = Repeatable()
            for flag in locations[partner] {
                let world = try XCTUnwrap(model.sample(using: &rng, partnerFlagAt: flag))
                XCTAssertEqual(world.view(for: seat), view)
                XCTAssertEqual(world.view(for: partner).pieces[flag]?.rank, .flag)
            }
            XCTAssertNil(model.sample(using: &rng, partnerFlagAt: locations[seat].first))
        }
    }

    func testContestedDefenderSamplesCoverEachRankAndRespectThePartnerFlag() throws {
        let view = try opening().view(for: 0)
        let model = try XCTUnwrap(HiddenInformation(view: view))
        let point = view.board.home(for: 1)[20]
        let flag = try XCTUnwrap(view.flagCandidates()[2].first)
        var rng = Repeatable()
        var ranks = Set<JunqiRank>()
        // A front station cannot start with a bomb, mine or flag.
        for probe in model.defenderHypotheses(at: point) {
            let world = try XCTUnwrap(probe.sample(using: &rng, partnerFlagAt: flag))
            XCTAssertEqual(world.view(for: 0), view)
            XCTAssertEqual(world.view(for: 2).pieces[flag]?.rank, .flag)
            let rank = try XCTUnwrap(world.view(for: 1).pieces[point]?.rank)
            XCTAssertTrue(ranks.insert(rank).inserted)
        }
        XCTAssertEqual(ranks, Set(JunqiRank.allCases.filter { $0.strength > 0 }))
        XCTAssertEqual(model.attackers(at: point), ranks)
        XCTAssertTrue(model.attackers(at: flag).isEmpty)
        XCTAssertTrue(model.attackers(at: -1).isEmpty)
        XCTAssertTrue(model.defenderHypotheses(at: flag).isEmpty)
        XCTAssertTrue(model.defenderHypotheses(at: -1).isEmpty)
    }

    func testIncompleteComparisonCannotChangeTheDecision() throws {
        var game = try opening()
        XCTAssertTrue(game.play(try XCTUnwrap(game.computerMove(difficulty: .expert)), by: 0))
        let view = game.view(for: 1)
        let prototype = try XCTUnwrap(TeamUltimate(view: view))
        // Neither side can finish this opening in one rotation. The
        // partner has two possible flags, so each batch takes two deals.
        let cycle = view.board.points.reduce(0) { $0 + view.targets(from: $1).count } * 8
        func stopped(at count: Int) throws -> TeamUltimate.Decision {
            var rng = Repeatable(seed: 88)
            let choice = try XCTUnwrap(prototype.choose(using: &rng, maxTransitions: count))
            XCTAssertEqual(choice.transitions, count)
            XCTAssertEqual(choice.completedDeals, 2 * (count / cycle))
            return choice
        }
        let fallback = view.computerMove(difficulty: .expert)
        XCTAssertEqual(try stopped(at: 0).move, fallback)
        XCTAssertEqual(try stopped(at: cycle / 2).move, fallback)
        XCTAssertEqual(try stopped(at: cycle - 1).move, fallback)
        let first = try stopped(at: cycle)
        XCTAssertNotEqual(first.move, fallback)
        XCTAssertEqual(try stopped(at: cycle + 1).move, first.move)
        XCTAssertEqual(try stopped(at: 2 * cycle - 1).move, first.move)
    }

    func testLastPlyStopsEveryLineAtTheMoveLimit() throws {
        var game = try opening()
        let board = JunqiBoard(variant: .teamHidden)
        var camps = [Int]()
        // Shuttle one front unit in each arm to a neighboring camp and
        // back. All four armies are still playable at the draw boundary.
        for ply in 0..<(JunqiGame.movesPerSeat * 4 - 1) {
            let seat = try XCTUnwrap(game.turn)
            let home = board.home(for: seat)[20]
            if ply < 4 {
                let targets = game.view(for: seat).targets(from: home)
                camps.append(try XCTUnwrap(targets.first(where: board.camps.contains)))
            }
            let outward = (ply / 4).isMultiple(of: 2)
            let move = JunqiMove.move(from: outward ? home : camps[seat], to: outward ? camps[seat] : home)
            guard game.play(move, by: seat) else { return XCTFail("Invalid shuttle at ply \(ply)") }
        }
        let view = game.view(for: 3)
        let policy = try XCTUnwrap(TeamUltimate(view: view))
        var rng = Repeatable()
        let count = view.board.points.reduce(0) { $0 + view.targets(from: $1).count }
        let result = try XCTUnwrap(policy.choose(using: &rng, maxTransitions: count * 2))
        XCTAssertEqual(result.completedDeals, 2)
        XCTAssertEqual(result.transitions, count * 2)
        XCTAssertEqual(result.move, view.computerMove(difficulty: .expert))
        XCTAssertTrue(game.play(result.move, by: 3))
        XCTAssertEqual(game.result, .draw)
    }

    func testCancellationDuringSamplingSuppressesEvenACompletedDecision() async throws {
        struct Interruptible: RandomNumberGenerator {
            var stream = Repeatable()
            var draws = 0
            var cancelAt = Int.max

            mutating func next() -> UInt64 {
                draws += 1
                if draws == cancelAt { withUnsafeCurrentTask { $0?.cancel() } }
                return stream.next()
            }
        }
        let view = try opening().view(for: 0)
        let policy = try XCTUnwrap(TeamUltimate(view: view))
        // Measure how many random numbers the first complete pair needs.
        // Cancel on the next draw, without depending on sampler internals.
        let work = view.board.points.reduce(0) { $0 + view.targets(from: $1).count } * 8
        var measured = Interruptible()
        let first = try XCTUnwrap(policy.choose(using: &measured, maxTransitions: work))
        XCTAssertEqual(first.completedDeals, 2)
        let stop = measured.draws + 1
        let (answer, cancelled) = await Task.detached {
            var interrupted = Interruptible(cancelAt: stop)
            let answer = policy.choose(using: &interrupted)
            return (answer, Task.isCancelled)
        }.value
        XCTAssertTrue(cancelled)
        XCTAssertNil(answer)
    }

    func testRefinementReservesTimeWithinEachThermalDeadline() {
        let states = [ProcessInfo.ThermalState.nominal, .nominal, .serious, .critical]
        for (i, state) in states.enumerated() {
            let budget = PracticeBudget(thermalState: state, lowPower: i == 1)
            XCTAssertEqual(TeamUltimate.refinementTime(budget), .milliseconds([7_000, 3_500, 1_750, 875][i]))
            XCTAssertLessThan(TeamUltimate.refinementTime(budget), .milliseconds(budget.limit(8_000)))
        }
    }

    func testExpiryUsesNoDrawAndCancellationSuppressesTheFallback() async throws {
        let view = try opening().view(for: 0)
        let prototype = try XCTUnwrap(TeamUltimate(view: view))
        var rng = Repeatable()
        let initialSeed = rng.seed
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        let choice = try XCTUnwrap(prototype.choose(using: &rng, budget: expired))
        XCTAssertEqual(choice.move, view.computerMove(difficulty: .expert))
        XCTAssertEqual(choice.completedDeals, 0)
        XCTAssertFalse(choice.usedComparison)
        XCTAssertEqual(choice.transitions, 0)
        XCTAssertEqual(rng.seed, initialSeed)
        let cancelled = await Task.detached {
            var random = Repeatable()
            withUnsafeCurrentTask { $0?.cancel() }
            return prototype.choose(using: &random)
        }.value
        XCTAssertNil(cancelled)
    }
}
