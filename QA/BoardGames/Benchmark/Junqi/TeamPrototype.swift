import Foundation
@testable import BoardKit

/// Tactical checks only. No access to the actual deployment during search.
final class PrototypeChecks {
    let variant: JunqiVariant

    init(variant: JunqiVariant) { self.variant = variant }

    private var times = [Int: [UInt64]]()
    private var transitions = 0
    private var interruptions = 0
    private(set) var defenses = 0
    let terminal = TeamTerminalChecks()

    func move(_ actor: JunqiView, thermal: ProcessInfo.ThermalState = .nominal,
              seed: UInt64 = 42) throws -> JunqiMove {
        var rng = DealGenerator(seed: seed)
        let start = DispatchTime.now().uptimeNanoseconds
        let budget = PracticeBudget(thermalState: thermal, lowPower: false)
        guard actor.variant == variant, let policy = TeamUltimate(view: actor),
              let choice = policy.choose(using: &rng, budget: budget) else {
            throw Problem("Missing prototype decision at ply \(actor.moveCount)")
        }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        if !choice.usedComparison {
            guard choice.transitions == 0, case let .move(_, t) = choice.move,
                  let owner = actor.pieces[t]?.owner, actor.flagCandidates()[owner] == [t] else {
                throw Problem("Unexpected fallback at ply \(actor.moveCount)")
            }
        } else if choice.completedDeals != TeamUltimate.dealLimit(budget) || choice.transitions <= 0 {
            throw Problem("Incomplete search at ply \(actor.moveCount), \(choice.completedDeals) full deals")
        }
        times[thermal.rawValue, default: []].append(elapsed)
        transitions += choice.transitions
        return choice.move
    }

    func checkDefense(_ game: JunqiGame, swap: JunqiGame? = nil, expected: JunqiMove? = nil) throws {
        try terminal.checkOutcomes(game)
        guard let seat = game.turn else { throw Problem("Missing active team player") }
        let actor = game.view(for: seat)
        var checked = [JunqiMove]()
        let stream = DealGenerator.searchSeed(ply: actor.moveCount)
        for (heat, seed) in [(ProcessInfo.ThermalState.nominal, UInt64(42)), (.serious, 42),
                             (.critical, 42), (.critical, 1), (.critical, 2), (.critical, 3), (.critical, 4),
                             (.nominal, stream), (.serious, stream), (.critical, stream)] {
            let action = try move(actor, thermal: heat, seed: seed)
            let context = "start \(game.startingSeat), ply \(game.moveCount), heat \(heat.rawValue), seed \(seed)"
            if let swap {
                guard swap.view(for: seat) == actor,
                      try move(swap.view(for: seat), thermal: heat, seed: seed) == action else {
                    throw Problem("Changed under an equivalent headquarters swap at \(context)")
                }
            }
            if checked.contains(action) { continue }
            guard expected == nil || action == expected else { throw Problem("Missed defense \(action) at \(context)") }
            var child = game
            guard child.play(action, by: seat) else { throw Problem("Illegal \(action) at \(context)") }
            try checkTeamEvidence(game, action: action)
            do { try verifyDefense(child, team: seat % 2) }
            catch { throw Problem("\(action) at \(context): \(error)") }
            checked.append(action)
        }
        try checkInterruptedDefense(game, swap: swap, expected: expected)
        defenses += 1
        print("Prototype defense", game.startingSeat, game.moveCount, checked)
    }

    /// Verify the move held between the first and last draw. Check it
    /// with host moves, including all partner answers to every enemy reply.
    private func checkInterruptedDefense(_ game: JunqiGame, swap: JunqiGame?, expected: JunqiMove?) throws {
        guard let seat = game.turn else { throw Problem("No acting player") }
        let view = game.view(for: seat)
        guard TeamRoutes.needsDefense(view), let policy = TeamUltimate(view: view) else {
            throw Problem("Expected an urgent team position")
        }
        let stream = DealGenerator.searchSeed(ply: view.moveCount)
        let context = "\(variant) start \(game.startingSeat), ply \(view.moveCount)"
        var initial = DealGenerator(seed: stream)
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        guard let early = policy.choose(using: &initial, budget: expired), early.completedDeals == 0,
              early.transitions == 0, initial.seed == stream, expected == nil || early.move == expected else {
            throw Problem("Lost initial defense at \(context)")
        }
        if let swap {
            let masked = swap.view(for: seat)
            guard masked == view, TeamUltimate(view: masked)?.choose(using: &initial, maxTransitions: 0) == early else {
                throw Problem("Hidden headquarters changed initial defense at \(context)")
            }
        }
        var child = game
        guard child.play(early.move, by: seat) else { throw Problem("Illegal initial defense at \(context)") }
        try checkTeamEvidence(game, action: early.move)
        try verifyDefense(child, team: seat % 2)
        // Include the one-deal Open and four-deal Hidden railway regressions.
        // Measure the final boundary because some lines have extra branches.
        for seed in [stream, 1, 15] {
            var rng = DealGenerator(seed: seed)
            let budget = PracticeBudget(thermalState: .critical, lowPower: false)
            guard let full = policy.choose(using: &rng, budget: budget),
                  full.usedComparison, full.completedDeals == TeamUltimate.dealLimit(budget), full.transitions > 0 else {
                throw Problem("No complete comparison at \(context), seed \(seed)")
            }
            if full.move != early.move {
                var next = game
                guard expected == nil || expected == full.move, next.play(full.move, by: seat) else {
                    throw Problem("Incorrect final defense at \(context), seed \(seed)")
                }
                try verifyDefense(next, team: seat % 2)
            }
            let round = view.board.points.reduce(0) { $0 + view.targets(from: $1).count } * 4
            let limits = [0, 1, round - 1, round, 2 * round - 1, 2 * round, 4 * round, full.transitions - 1]
            for limit in limits where limit < full.transitions {
                var draw = DealGenerator(seed: seed)
                let critical = PracticeBudget(thermalState: .critical, lowPower: false)
                guard let result = policy.choose(using: &draw, budget: critical, maxTransitions: limit),
                      result.transitions == limit, result.completedDeals < full.completedDeals,
                      result.move == early.move else {
                    throw Problem("Lost defense at \(context), seed \(seed), limit \(limit)")
                }
                var log = SearchLog()
                log.record(result, in: view)
                guard log.usedComparison == [false], log.fallbacks == 1,
                      log.completedDeals == [result.completedDeals], log.transitions == [limit] else {
                    throw Problem("Misreported emergency move at \(context), seed \(seed), limit \(limit)")
                }
                interruptions += 1
            }
        }
    }

    /// Check zero-work survival and short comparisons directly against
    /// the host. More than one safe move can exist on these layouts.
    func checkEarlySurvival(_ game: JunqiGame, name: String) throws {
        let actor = game.view(for: game.turn)
        guard let seat = game.turn, let policy = TeamUltimate(view: actor) else { throw Problem("No active player") }
        let round = actor.board.points.reduce(0) { $0 + actor.targets(from: $1).count } * 4
        var checked = [JunqiMove]()
        for limit in [0, round - 1, round, 2 * round, 4 * round] {
            var rng = DealGenerator(seed: DealGenerator.searchSeed(ply: actor.moveCount))
            let budget = PracticeBudget(thermalState: .critical, lowPower: false)
            guard let d = policy.choose(using: &rng, budget: budget, maxTransitions: limit),
                  d.transitions == limit else { throw Problem("Missed cutoff at \(name), limit \(limit)") }
            if checked.contains(d.move) { continue }
            var child = game
            guard child.play(d.move, by: seat), child.view(for: seat).canPlay(seat) else {
                throw Problem("Lost early mobility in \(name), limit \(limit)")
            }
            try verifyDefense(child, team: seat % 2)
            checked.append(d.move)
        }
        print("Passed early survival", name, game.startingSeat, checked)
    }

    /// A short prefix of the shuffled rank hypotheses must not turn
    /// a required interception into a weaker capture. Exercise both sides
    /// of four work cutoffs with the match stream and the thermal seeds.
    func checkInterception(_ view: JunqiView, expected: JunqiMove, name: String) throws {
        guard let policy = TeamUltimate(view: view) else { throw Problem("No active player for \(name)") }
        let round = view.board.points.reduce(0) { $0 + view.targets(from: $1).count } * 4
        let limits = [0] + (1...4).flatMap { [round * $0 - 1, round * $0] }
        let stream = DealGenerator.searchSeed(ply: view.moveCount)
        for seed in [42, 1, 2, 3, 4, stream] {
            for limit in limits {
                var rng = DealGenerator(seed: seed)
                let budget = PracticeBudget(thermalState: .critical, lowPower: false)
                guard let d = policy.choose(using: &rng, budget: budget, maxTransitions: limit),
                      d.transitions == limit, d.move == expected else {
                    let whereAt = "\(name), start \(view.startingSeat), seed \(seed), limit \(limit)"
                    throw Problem("Lost early interception at \(whereAt)")
                }
            }
        }
        print("Passed early interception", name, view.startingSeat, "cutoffs", limits)
    }

    /// At ply 250 the fourth seat can try either partner headquarters.
    /// Only the trade removes that attacker. Interrupt both at a complete
    /// deal and one transition before the next deal can affect the result.
    func checkEarlyDefense(_ game: JunqiGame, flag: Int) throws {
        let start = game.startingSeat
        let actor = game.view(for: game.turn)
        let trade = JunqiMove.move(from: rotateTeamPoint(263, start), to: rotateTeamPoint(280, start))
        let flags = actor.flagCandidates()[start]
        guard actor.variant == variant, let policy = TeamUltimate(view: actor),
              flags.contains(flag), flags.count == (variant == .teamOpen ? 1 : 2) else {
            throw Problem("Wrong partner visibility at start " + String(start))
        }
        // In Team Open the fourth seat tries both headquarters on the
        // 16 non-trade lines. Hidden publishes comparisons in pairs.
        let work = 17 * 4 + (variant == .teamOpen ? 16 : 0)
        var opening = DealGenerator(seed: 42)
        guard policy.choose(using: &opening, maxTransitions: 0)?.move == trade else {
            throw Problem("Missing emergency trade at start \(start), flag \(flag)")
        }
        for deals in 1...4 {
            for limit in [work * deals, work * (deals + 1) - 1] {
                var rng = DealGenerator(seed: DealGenerator.searchSeed(ply: actor.moveCount))
                let budget = PracticeBudget(thermalState: .critical, lowPower: false)
                guard let choice = policy.choose(using: &rng, budget: budget, maxTransitions: limit),
                      choice.move == trade, choice.transitions == limit, choice.completedDeals == (variant == .teamOpen ? deals : deals / 2 * 2) else {
                    throw Problem("Missed early defense at start \(start), flag \(flag), limit \(limit)")
                }
            }
        }
        print("Passed early defense", start, flag, "after 1–4 deals and during the following deal")
    }

    func report() {
        for heat in times.keys.sorted() {
            guard let values = times[heat]?.sorted(), let max = values.last else { continue }
            let p95 = values[(values.count * 95 - 1) / 100]
            print("Thermal state", heat, "decisions", values.count, "p95 ms", Double(p95) / 1e6,
                  "max ms", Double(max) / 1e6)
        }
        print("Simulated transitions", transitions)
        print("Passed", interruptions, "urgent search cutoffs")
        print("Checked", terminal.forecasts, "forecasts and", terminal.answers, "host replies")
        print("Passed", terminal.endgames, "terminal positions and", terminal.stops, "cutoffs")
    }
}

func teamPrototype(_ variant: JunqiVariant) throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("variants.json"))
    let fixtures = try JSONDecoder().decode([VariantCase].self, from: data).filter {
        $0.deck == nil && ($0.mode == nil || $0.mode == variant)
    }
    guard fixtures.count >= 10, Set(fixtures.map(\.name)).count == fixtures.count else {
        throw Problem("Missing or duplicate \(variant) positions")
    }
    let checks = PrototypeChecks(variant: variant)
    try checks.terminal.run(variant: variant, fixtures: fixtures)
    try teamSafety(prototype: checks)
    var layouts = 0
    for fixture in fixtures {
        for start in 0..<4 {
            let count = try fixture.check(variant, start: start, prototype: checks)
            // Also check the stream used by the paired driver. Alternative
            // safe actions are valid, so test outcomes on each deployment.
            for heat in [ProcessInfo.ThermalState.nominal, .critical] {
                guard try fixture.check(variant, start: start, prototype: checks, matchHeat: heat) == count else {
                    throw Problem("Changed layout count at \(fixture.name), start \(start)")
                }
            }
            layouts += count
        }
    }
    checks.report()
    print("Passed", fixtures.count * 4, variant, "positions across", layouts, "related layouts and",
          checks.defenses, "defense checks")
}
