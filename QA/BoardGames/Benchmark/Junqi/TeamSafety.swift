import Foundation
@testable import BoardKit

/// Reuse the legal endgames in variants.json. The seat order of their
/// deployments stays fixed when the entire game rotates.
func teamSafety() throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("variants.json"))
    let cases = try JSONDecoder().decode([VariantCase].self, from: data)
    func replay(_ name: String, _ mode: JunqiVariant, _ start: Int, swaps: [(Int, Int, Int)],
                moves: [[Int]]) throws -> JunqiGame {
        guard let fixture = cases.first(where: { $0.name == name }), var armies = fixture.armies else {
            throw Problem("Missing team fixture \(name)")
        }
        for (army, a, b) in swaps { armies[army].swapAt(a, b) }
        var game = JunqiGame(variant: mode, startingSeat: start)
        for army in armies {
            guard let seat = game.turn, game.play(.deploy(army), by: seat) else { throw Problem("Invalid army") }
        }
        for m in fixture.moves + moves {
            guard m.count == 2, let seat = game.turn,
                  game.play(.move(from: rotate(m[0], start), to: rotate(m[1], start)), by: seat) else {
                throw Problem("Invalid \(name) reply at ply \(game.moveCount)")
            }
        }
        return game
    }

    func rotate(_ point: Int, _ start: Int) -> Int {
        (0..<start).reduce(point) { p, _ in p % 17 * 17 + 16 - p / 17 }
    }

    func check(_ game: JunqiGame, swap: JunqiGame? = nil, expected: JunqiMove? = nil) throws {
        guard let seat = game.turn else { throw Problem("Expected an active game") }
        let view = game.view(for: seat)
        guard let team = TeamTactics(view: view, seat: seat) else { throw Problem("Missing tactical search") }
        let candidates = team.safetyPass(budget: PracticeBudget())
        let legal = view.board.points.flatMap { p in view.targets(from: p).map { JunqiMove.move(from: p, to: $0) } }
        guard candidates.map(\.move) == legal, candidates.contains(where: \.deferred) else {
            throw Problem("Safety pass missed legal candidates or did not exercise refinement")
        }
        // Deterministic stop between passes, independent of the machine's speed.
        let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
        let actions = [
            team.refine(candidates, budget: expired),
            view.coveredMove(for: seat, budget: PracticeBudget(thermalState: .critical, lowPower: false)),
            view.coveredMove(for: seat, budget: PracticeBudget(thermalState: .serious, lowPower: false)),
            view.computerMove(difficulty: .ultimate),
        ]
        if let swap {
            guard swap.view(for: seat) == view, swap.computerMove(difficulty: .ultimate) == expected else {
                throw Problem("Partner headquarters swap changed the view or decision")
            }
        }
        var checked = [JunqiMove]()
        for action in actions {
            guard let action, expected == nil || action == expected else { throw Problem("Missed team defense") }
            if checked.contains(action) { continue }
            try checkTeamEvidence(game, action: action)
            var child = game
            guard child.play(action, by: seat) else { throw Problem("Illegal team defense") }
            try verifyDefense(child, team: seat % 2)
            checked.append(action)
        }
        print("Team safety", game.variant, game.startingSeat, game.moveCount, "candidates", legal.count,
              "safe across four budgets", checked)
    }

    let flagMoves = [
        [23,41],[91,108],[263,246],[244,261], [27,23],[108,110],[265,247],[261,262],
        [23,261],[110,112],[212,211],[138,121], [41,59],[112,197],[211,212],[121,138],
        [59,41],[197,214],[212,211],[138,121], [41,59],[214,231],[211,212],[121,138],
        [59,41],[231,248],[212,211],[138,121], [41,59],[248,265],[211,212],[121,138],
        [59,41],[265,264],[212,211],[138,121],
    ]
    let railMoves = [
        [43,25],[95,77],[228,245],[42,59], [25,23],[77,60],[245,246],[59,42],
        [23,91],[60,43],[212,211],[42,59], [91,108],[43,60],[211,212],[59,42],
    ]
    for start in 0..<4 {
        let swaps = [(2,1,9),(0,12,11),(0,3,9)]
        let flag = try replay("boxed-brigade", .teamHidden, start, swaps: swaps, moves: flagMoves)
        // Only the original placement has a defense against both attackers.
        let swap = try replay("boxed-brigade", .teamHidden, start, swaps: swaps + [(0,1,3)], moves: flagMoves)
        try check(flag, swap: swap, expected: .move(from: rotate(261, start), to: rotate(262, start)))
        for mode in [JunqiVariant.teamHidden, .teamOpen] {
            try check(replay("fourth-many-replies", mode, start, swaps: [(2,1,10)], moves: railMoves))
        }
    }
}
