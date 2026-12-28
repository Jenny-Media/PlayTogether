import Foundation
@testable import BoardKit

/// Tactical checks only. No access to the actual deployment during search.
final class PrototypeChecks {
    private var times = [Int: [UInt64]]()
    private var transitions = 0
    private(set) var defenses = 0

    func move(_ actor: JunqiView, thermal: ProcessInfo.ThermalState = .nominal,
              seed: UInt64 = 42) throws -> JunqiMove {
        var rng = DealGenerator(seed: seed)
        let start = DispatchTime.now().uptimeNanoseconds
        let budget = PracticeBudget(thermalState: thermal, lowPower: false)
        guard let policy = TeamHiddenUltimate(view: actor),
              let choice = policy.choose(using: &rng, budget: budget) else {
            throw Problem("Missing prototype decision at ply \(actor.moveCount)")
        }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        if choice.completedDeals == 0 {
            guard choice.transitions == 0, case let .move(_, t) = choice.move,
                  let owner = actor.pieces[t]?.owner, actor.flagCandidates()[owner] == [t] else {
                throw Problem("Unexpected fallback at ply \(actor.moveCount)")
            }
        } else if choice.completedDeals != TeamHiddenUltimate.dealLimit(budget) || choice.transitions <= 0 {
            throw Problem("Incomplete search at ply \(actor.moveCount), \(choice.completedDeals) full deals")
        }
        times[thermal.rawValue, default: []].append(elapsed)
        transitions += choice.transitions
        return choice.move
    }

    func checkDefense(_ game: JunqiGame, swap: JunqiGame? = nil, expected: JunqiMove? = nil) throws {
        guard let seat = game.turn else { throw Problem("Missing active team player") }
        let actor = game.view(for: seat)
        var checked = [JunqiMove]()
        for (heat, seed) in [(ProcessInfo.ThermalState.nominal, UInt64(42)), (.serious, 42),
                             (.critical, 42), (.critical, 1), (.critical, 2), (.critical, 3), (.critical, 4)] {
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
        defenses += 1
        print("Prototype defense", game.startingSeat, game.moveCount, checked)
    }

    func report() {
        for heat in times.keys.sorted() {
            guard let values = times[heat]?.sorted(), let max = values.last else { continue }
            let p95 = values[(values.count * 95 - 1) / 100]
            print("Thermal state", heat, "decisions", values.count, "p95 ms", Double(p95) / 1e6,
                  "max ms", Double(max) / 1e6)
        }
        print("Simulated transitions", transitions)
    }
}

func teamPrototype() throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("variants.json"))
    let fixtures = try JSONDecoder().decode([VariantCase].self, from: data).filter {
        $0.deck == nil && ($0.mode == nil || $0.mode == .teamHidden)
    }
    guard fixtures.count >= 10, Set(fixtures.map(\.name)).count == fixtures.count else {
        throw Problem("Missing or duplicate Team Hidden positions")
    }
    let checks = PrototypeChecks()
    try teamSafety(prototype: checks)
    var layouts = 0
    for fixture in fixtures {
        for start in 0..<4 {
            layouts += try fixture.check(.teamHidden, start: start, prototype: checks)
        }
    }
    checks.report()
    print("Passed", fixtures.count * 4, "Team Hidden positions across", layouts, "related layouts and",
          checks.defenses, "defense checks")
}
