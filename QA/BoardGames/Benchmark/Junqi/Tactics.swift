import BoardKit
import Foundation

struct Fixture: Decodable {
    enum Goal: String, Decodable { case safe, win, lastTurnWin, chance, play, avoid }
    let name: String
    let goal: Goal
    let target: [Int]?
    let armies: [[JunqiRank]]
    let moves: [[Int]]

    func rotated() -> Fixture {
        let last = JunqiGame(variant: .hidden).view(for: nil).pieces.count - 1
        func turn(_ p: Int) -> Int { last - p }
        return Fixture(name: name + " rotated", goal: goal, target: target?.map(turn),
                       armies: armies.reversed(), moves: moves.map { $0.map(turn) })
    }

    func restore(_ deployment: [[JunqiRank]], start: Int = 0) -> JunqiGame? {
        var game = JunqiGame(variant: .hidden, startingSeat: start)
        for seat in [start, 1 - start] {
            guard deployment.indices.contains(seat), game.play(.deploy(deployment[seat]), by: seat) else { return nil }
        }
        for move in moves {
            guard move.count == 2, let seat = game.turn,
                  game.play(.move(from: move[0], to: move[1]), by: seat) else { return nil }
        }
        return game.turn == nil ? nil : game
    }

    // Test actual replies through the host rules. Never pass a host position
    // to the candidate, which receives only the public player projection.
    func passes(_ move: JunqiMove, in game: JunqiGame) -> Bool {
        var next = game
        guard let seat = next.turn, next.play(move, by: seat),
              case let .move(from, to) = move else { return false }
        switch goal {
        case .lastTurnWin:
            return game.moveCount == 2 * JunqiGame.movesPerSeat - 1 && next.result == .win(seat)
        case .win:
            if next.result == .win(seat) { return true }
            // An unseen swap can remove the win entirely. Still check that
            // the choice is safe when no legal move wins this deployment.
            let view = game.view(for: seat)
            for p in view.board.points {
                for t in view.targets(from: p) {
                    var trial = game
                    precondition(trial.play(.move(from: p, to: t), by: seat))
                    if trial.result == .win(seat) { return false }
                }
            }
            fallthrough
        case .safe:
            return safe(next, for: seat)
        case .chance, .play: return [from, to] == target
        case .avoid: return [from, to] != target
        }
    }

    private func safe(_ next: JunqiGame, for seat: Int) -> Bool {
        guard let enemy = next.turn else { return next.result != .win(1 - seat) }
        let view = next.view(for: enemy)
        for p in view.board.points {
            for t in view.targets(from: p) {
                var end = next
                precondition(end.play(.move(from: p, to: t), by: enemy))
                if end.result == .win(enemy) { return false }
            }
        }
        return true
    }

    func check(hidden: HiddenChecks?, start: Int = 0, level: BoardDifficulty = .ultimate) throws -> (Int, Int) {
        guard armies.count == 2, let g = restore(armies, start: start), let s = g.turn else {
            throw Problem("Invalid fixture \(name)")
        }
        let view = g.view(for: s)
        let roundTrip = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(view))
        guard roundTrip == view else { throw Problem("Changed projection for \(name)") }
        let actions: [JunqiMove]
        if let hidden {
            actions = try hidden.moves(roundTrip)
        } else {
            actions = roundTrip.computerMove(difficulty: level).map { [$0] } ?? []
        }
        guard let action = actions.first else {
            throw Problem("No move after restoring \(name)")
        }
        guard let inference = roundTrip.hiddenArmy() else { throw Problem("No inference in \(name)") }
        var checked = 0, failed = 0
        // Vary the rival layout while holding ALL public information fixed.
        // Each single swap of two unequal ranks gives a distinct deployment.
        let enemy = 1 - s
        for i in 0..<25 {
            for j in i..<25 {
                if i == j && i != 0 { continue }
                if i != j && armies[enemy][i] == armies[enemy][j] { continue }
                var variant = armies
                variant[enemy].swapAt(i, j)
                guard let game = restore(variant, start: start), game.view(for: s) == view else { continue }
                if hidden != nil {
                    let actor = game.view(for: s)
                    var rng = DealGenerator(seed: DealGenerator.duelSeed(ply: actor.moveCount))
                    guard HiddenUltimate(view: actor)?.choose(using: &rng)?.move == action else {
                        throw Problem("Hidden decision changed under an invisible swap in \(name)")
                    }
                    try checkHiddenEvidence(game, view: actor)
                } else if game.computerMove(difficulty: level) != action {
                    throw Problem("Different decision for the same view in \(name)")
                }
                // Test-only oracle. Inference is complete before inspecting
                // the restored layout and must still admit its actual ranks.
                let rival = game.view(for: enemy)
                for p in view.board.points where view.pieces[p]?.owner == enemy {
                    guard let rank = rival.pieces[p]?.rank, inference.options[p].contains(rank) else {
                        throw Problem("Excluded a real rank at \(p) in \(name)")
                    }
                }
                checked += 1
                if !actions.allSatisfy({ passes($0, in: game) }) { failed += 1 }
            }
        }
        print(name, level, action, "passed", checked - failed, "/", checked)
        return (checked, failed)
    }
}

func tactics(hidden: HiddenChecks? = nil) throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let cases = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: path.appendingPathComponent("positions.json")))
    guard cases.count >= 30, Set(cases.map(\.name)).count == cases.count else { throw Problem("Empty or duplicate cases") }
    if hidden == nil {
        // Both practice policies must keep a possible escape, including
        // when another move defends the flag but loses the last mobile unit.
        let practice = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: path.appendingPathComponent("practice.json")))
        guard practice.count == 1, let joint = practice.first, joint.name == "shared-engineer",
              joint.goal == .safe, joint.moves.count == 68 else { throw Problem("Missing shared-engineer") }
        var checks = [(Fixture, Int)]()
        for (name, expected) in [("two-defenders", 49), ("last-regiment", 57)] {
            guard let test = cases.first(where: { $0.name == name }) else { throw Problem("Missing \(name)") }
            checks.append((test, expected))
        }
        // The same last platoon with different recent routes. Two enemy
        // points can each be an engineer, but only one engineer remains.
        for ply in [56, 64, 68] {
            let test = Fixture(name: "\(joint.name)-\(ply)", goal: .safe, target: nil,
                               armies: joint.armies, moves: Array(joint.moves.prefix(ply)))
            checks.append((test, 56))
        }
        for (test, expected) in checks {
            for level in [BoardDifficulty.medium, .hard] {
                for start in 0...1 {
                    let fixture = start == 0 ? test : test.rotated()
                    let (count, failed) = try fixture.check(hidden: nil, start: start, level: level)
                    guard count == expected, failed == 0 else {
                        throw Problem("Failed \(level) at \(fixture.name), \(failed) misses in \(count)/\(expected) layouts")
                    }
                }
            }
        }
    }
    var total = 0, failures = 0, missed = 0, positions = 0
    for test in cases {
        for start in 0..<(hidden == nil ? 1 : 2) {
            let fixture = start == 0 ? test : test.rotated()
            let (count, failed) = try fixture.check(hidden: hidden, start: start)
            guard count > 0 else { throw Problem("No legal deployment for " + fixture.name) }
            positions += 1
            total += count
            failures += failed
            if failed > 0 { missed += 1 }
        }
    }
    print("Passed \(positions - missed)/\(positions) positions, \(total - failures)/\(total) legal deployments")
    if missed > 0 { throw Problem("Tactical regressions in \(missed) positions") }
}
