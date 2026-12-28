import BoardKit
import Foundation

struct Fixture: Decodable {
    enum Goal: String, Decodable { case safe, win, lastTurnWin, chance, play, avoid }
    let name: String
    let goal: Goal
    let target: [Int]?
    let armies: [[JunqiRank]]
    let moves: [[Int]]

    func restore(_ deployment: [[JunqiRank]]) -> JunqiGame? {
        var game = JunqiGame(variant: .hidden)
        for (seat, ranks) in deployment.enumerated() {
            guard game.play(.deploy(ranks), by: seat) else { return nil }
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

    func check(hidden: HiddenChecks?) throws -> (Int, Int) {
        guard armies.count == 2, let g = restore(armies), let s = g.turn else {
            throw Problem("Invalid fixture \(name)")
        }
        let view = g.view(for: s)
        let roundTrip = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(view))
        guard roundTrip == view else { throw Problem("Changed projection for \(name)") }
        let actions: [JunqiMove]
        if let hidden {
            actions = try hidden.moves(roundTrip)
        } else {
            actions = roundTrip.computerMove(difficulty: .ultimate).map { [$0] } ?? []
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
                guard let game = restore(variant), game.view(for: s) == view else { continue }
                if hidden != nil {
                    let actor = game.view(for: s)
                    var rng = DealGenerator(seed: DealGenerator.duelSeed(ply: actor.moveCount))
                    guard HiddenUltimate(view: actor)?.choose(using: &rng)?.move == action else {
                        throw Problem("Hidden decision changed under an invisible swap in \(name)")
                    }
                    try checkHiddenEvidence(game, view: actor)
                } else if game.computerMove(difficulty: .ultimate) != action {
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
        print(name, action, "passed", checked - failed, "/", checked)
        return (checked, failed)
    }
}

func tactics(hidden: HiddenChecks? = nil) throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let cases = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: path.appendingPathComponent("positions.json")))
    guard cases.count >= 30, Set(cases.map(\.name)).count == cases.count else { throw Problem("Empty or duplicate cases") }
    var total = 0, failures = 0, missed = 0
    for test in cases {
        let (count, failed) = try test.check(hidden: hidden)
        total += count
        failures += failed
        if failed > 0 { missed += 1 }
    }
    print("Passed \(cases.count - missed)/\(cases.count) positions, \(total - failures)/\(total) legal deployments")
    if missed > 0 { throw Problem("Tactical regressions in \(missed) positions") }
}
