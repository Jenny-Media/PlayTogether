import Foundation
@testable import BoardKit

/// Replay the duel fixtures as Open games. The ranks are public, so the
/// oracle checks every immediate win and losing reply directly on the host,
/// independent of the search and its move ordering.
func openPrototype() throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("positions.json"))
    let cases = try JSONDecoder().decode([Fixture].self, from: data)
    guard cases.count >= 30, Set(cases.map(\.name)).count == cases.count else {
        throw Problem("Missing or duplicate Open cases")
    }
    func legal(_ game: JunqiGame) -> [JunqiMove] {
        guard let seat = game.turn else { return [] }
        let actor = game.view(for: seat)
        return actor.board.points.flatMap { p in
            actor.targets(from: p).map { JunqiMove.move(from: p, to: $0) }
        }
    }
    func play(_ game: JunqiGame, _ move: JunqiMove) throws -> JunqiGame {
        var child = game
        guard let actor = game.turn, child.play(move, by: actor) else { throw Problem("Illegal Open move") }
        return child
    }
    var times = [[UInt64]](repeating: [], count: 4)
    var forced = 0, defenses = 0, lost = 0, responses = 0
    for fixture in cases {
        for start in 0..<2 {
            let id = "\(fixture.name) start \(start)"
            var game = JunqiGame(variant: .open, startingSeat: start)
            let last = game.view(for: nil).pieces.count - 1
            func point(_ p: Int) -> Int { start == 0 ? p : last - p }
            for army in fixture.armies { game = try play(game, .deploy(army)) }
            for move in fixture.moves {
                guard move.count == 2 else { throw Problem("Invalid move at \(id)") }
                game = try play(game, .move(from: point(move[0]), to: point(move[1])))
            }
            guard let actor = game.turn else { throw Problem("Inactive fixture at \(id)") }
            let view = game.view(for: actor)
            let projection = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(view))
            let moves = legal(game)
            guard !moves.isEmpty, projection == view, let branch = projection.openSimulation(),
                  branch.legalPlays == moves, branch.view(for: 1 - actor) == game.view(for: 1 - actor),
                  let policy = OpenUltimate(view: projection) else { throw Problem("No Open search at \(id)") }
            var wins = [JunqiMove](), safe = [JunqiMove]()
            for move in moves {
                let child = try play(game, move)
                if child.result == .win(actor) { wins.append(move) }
                var loses = child.result == .win(1 - actor)
                for reply in legal(child) {
                    responses += 1
                    if try play(child, reply).result == .win(1 - actor) { loses = true }
                }
                guard case let .move(from, to) = move, let rank = projection.pieces[from]?.rank else {
                    throw Problem("Missing Open mover at \(id)")
                }
                let battle = projection.pieces[to]?.rank.map { JunqiBattle.resolve(rank, against: $0) }
                guard projection.losesInOpen(from: from, to: to, battle: battle, for: actor) == loses else {
                    throw Problem("Open safety disagrees with host at \(id), \(move)")
                }
                if !loses { safe.append(move) }
            }
            if !wins.isEmpty { forced += 1 }
            else if safe.isEmpty { lost += 1 }
            else if safe.count < moves.count { defenses += 1 }
            let allowed = !wins.isEmpty ? wins : safe.isEmpty ? moves : safe
            let expired = PracticeBudget(thermalState: .critical, lowPower: false, start: .now - .seconds(2))
            // Every practice level above Easy should avoid immediate loss
            // when possible, including searches that expire before starting.
            var hard = JunqiTactics(view: projection, budget: expired, depthLimit: 1)
            var expert = JunqiTactics(view: projection, budget: expired, depthLimit: 2)
            let practice = [projection.computerMove(difficulty: .medium),
                            projection.computerMove(difficulty: .hard), hard.choose(for: actor),
                            projection.computerMove(difficulty: .expert), expert.choose(for: actor)]
            for choice in practice {
                guard let choice, (safe.isEmpty ? moves : safe).contains(choice) else {
                    throw Problem("Unprotected practice move at \(id)")
                }
            }
            guard let early = policy.choose(budget: expired), early == policy.choose(stopAfter: 0),
                  allowed.contains(early.move), early.transitions <= 4_096 else {
                throw Problem("Unprotected Open move at \(id)")
            }
            for (index, heat) in [ProcessInfo.ThermalState.nominal, .nominal, .serious, .critical].enumerated() {
                let startTime = DispatchTime.now().uptimeNanoseconds
                let budget = PracticeBudget(thermalState: heat, lowPower: index == 1)
                guard let decision = policy.choose(budget: budget), decision.checkedSafety,
                      allowed.contains(decision.move) else { throw Problem("Missed \(id), budget \(index)") }
                let time = DispatchTime.now().uptimeNanoseconds - startTime
                guard !budget.shouldStop, time <= 8_000_000_000 else { throw Problem("Expired at \(id)") }
                times[index].append(time)
            }
            print(id, "wins", wins.count, "safe", safe.count, "legal", moves.count)
        }
    }
    for (i, values) in times.enumerated() {
        let sorted = values.sorted()
        print(["nominal", "low power", "serious", "critical"][i], "decisions", sorted.count,
              "p95 ms", Double(sorted[(sorted.count * 95 - 1) / 100]) / 1e6,
              "max ms", Double(sorted.last!) / 1e6)
    }
    print("Passed", cases.count * 2, "Open positions, wins", forced, "defenses", defenses,
          "unavoidable losses", lost, "replies", responses)
}
