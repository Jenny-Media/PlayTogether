import Foundation
@testable import BoardKit

/// Exercise the match stream, short thermal deadlines and other independent
/// streams. Recheck each different move on every indistinguishable layout.
final class HiddenChecks {
    private var alternatives = 0
    private var times = [[UInt64]](repeating: [], count: 4)

    func moves(_ actor: JunqiView) throws -> [JunqiMove] {
        guard let policy = HiddenUltimate(view: actor) else { throw Problem("Missing Hidden policy") }
        let stream = DealGenerator.duelSeed(ply: actor.moveCount)
        var initial = DealGenerator(seed: stream)
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        guard let early = policy.choose(using: &initial, budget: expired), early.transitions == 0,
              early.completedDeals == 0, initial.seed == stream else { throw Problem("No Hidden incumbent") }
        let heats = [ProcessInfo.ThermalState.nominal, .nominal, .serious, .critical]
        var choices = [JunqiMove]()
        var modes = [(0, stream), (1, stream), (2, stream), (3, stream)]
        for seed: UInt64 in [0, 1, 2, 3, 4, 42, 53, 63, 82, 95, 112, 149, 225, 921, 1412, 1815, 2337] {
            modes.append((0, seed))
            modes.append((3, seed))
        }
        for (mode, seed) in modes {
            var rng = DealGenerator(seed: seed)
            let start = DispatchTime.now().uptimeNanoseconds
            let budget = PracticeBudget(thermalState: heats[mode], lowPower: mode == 1)
            guard let result = policy.choose(using: &rng, budget: budget), !budget.shouldStop else {
                throw Problem("Missing or expired Hidden decision at ply \(actor.moveCount)")
            }
            times[mode].append(DispatchTime.now().uptimeNanoseconds - start)
            if result.completedDeals == 0 {
                guard result.transitions == 0, case let .move(_, t) = result.move,
                      let owner = actor.pieces[t]?.owner, actor.flagCandidates()[owner] == [t] else {
                    throw Problem("Unexpected fallback at ply \(actor.moveCount)")
                }
            } else if result.completedDeals != HiddenUltimate.dealLimit(budget) || result.transitions <= 0 {
                throw Problem("Incomplete Hidden search at ply \(actor.moveCount)")
            }
            if !choices.contains(result.move) { choices.append(result.move) }
        }
        // Also challenge the guard directly. A proposal need never have
        // won the sampled comparison to be checked against every layout.
        guard let seat = actor.turn, let duel = HiddenDuel(view: actor, seat: seat) else {
            throw Problem("Missing public rank solver")
        }
        var allowed = [early.move]
        for p in actor.board.points {
            for t in actor.targets(from: p) {
                let proposal = JunqiMove.move(from: p, to: t)
                if proposal != early.move && duel.allowsReplacement(of: early.move, with: proposal) {
                    allowed.append(proposal)
                    alternatives += 1
                }
            }
        }
        guard choices.allSatisfy(allowed.contains) else { throw Problem("Unprotected Hidden decision") }
        for move in allowed where !choices.contains(move) { choices.append(move) }
        return choices
    }

    func report() {
        print("Checked", alternatives, "permitted alternatives in addition to incumbents")
        for (i, values) in times.enumerated() {
            let sorted = values.sorted()
            print(["nominal", "low power", "serious", "critical"][i], "decisions", sorted.count,
                  "p95 ms", Double(sorted[(sorted.count * 95 - 1) / 100]) / 1e6,
                  "max ms", Double(sorted.last!) / 1e6)
        }
    }
}

func hiddenPrototype() throws {
    let checks = HiddenChecks()
    try tactics(hidden: checks)
    checks.report()
}
