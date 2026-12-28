import Foundation
@testable import BoardKit

/// Exercise the public search on both orientations. The host can swap the
/// unseen cards to verify each branch, but passes only a projection to the AI.
func flipPrototype() throws {
    let directory = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: directory.appendingPathComponent("variants.json"))
    let fixtures = try JSONDecoder().decode([VariantCase].self, from: data).filter { $0.deck != nil }
    let required = ["two-cards", "final-mine", "limit-mine", "limit-flag", "final-flag",
                    "approach", "rail-block", "trade", "camp"]
    let names = Set(fixtures.map(\.name))
    guard names.isSuperset(of: required), names.count == fixtures.count else {
        throw Problem("Missing or duplicate Flip fixtures")
    }
    let board = JunqiBoard(variant: .flip)
    let points = board.home(for: 0) + board.home(for: 1)
    func play(_ game: JunqiGame, _ move: JunqiMove) throws -> JunqiGame {
        var copy = game
        guard let actor = copy.turn, copy.play(move, by: actor) else { throw Problem("Illegal Flip action \(move)") }
        return copy
    }
    func legal(_ game: JunqiGame) -> [JunqiMove] {
        let actor = game.view(for: game.turn)
        return board.points.flatMap { p -> [JunqiMove] in
            if actor.canFlip(p) { return [.flip(p)] }
            return actor.targets(from: p).map { .move(from: p, to: $0) }
        }
    }

    var branches = 0, replies = 0, probes = 0, swapped = 0
    var times = [[UInt64]](repeating: [], count: 4)
    for fixture in fixtures {
        for start in 0...1 {
            let id = "\(fixture.name) start \(start)"
            func point(_ p: Int) -> Int { start == 0 ? p : board.points.count - 1 - p }
            var deck = try (fixture.deck ?? []).map { token -> JunqiPiece in
                guard let owner = Int(token.prefix(1)), (0...1).contains(owner),
                      let rank = JunqiRank(rawValue: String(token.dropFirst())) else { throw Problem("Bad card at \(id)") }
                return JunqiPiece(owner: owner ^ start, rank: rank)
            }
            guard JunqiSimulator(variant: .flip, startingSeat: start, deck: deck) != nil else {
                throw Problem("Bad deck at \(id)")
            }
            if start == 1 { deck = Array(deck.suffix(25) + deck.prefix(25)) }
            func replay(_ cards: [JunqiPiece]) throws -> JunqiGame {
                var game = JunqiGame(variant: .flip, startingSeat: start, deck: cards)
                for move in fixture.moves {
                    guard (1...2).contains(move.count) else { throw Problem("Bad move at \(id)") }
                    game = try play(game, move.count == 1 ? .flip(point(move[0])) :
                        .move(from: point(move[0]), to: point(move[1])))
                }
                return game
            }
            let game = try replay(deck)
            guard let actor = game.turn else { throw Problem("Finished fixture \(id)") }
            let view = game.view(for: actor)
            let encoded = try JSONEncoder().encode(view)
            let copy = try JSONDecoder().decode(JunqiView.self, from: encoded)
            let covered = points.indices.filter { view.canFlip(points[$0]) }
            let inventory = Dictionary(grouping: covered, by: { deck[$0] })
            guard copy == view, let root = FlipPosition(view: copy), let policy = FlipUltimate(view: copy),
                  root.moves == legal(game), root.count == covered.count, root.outcomes.count == inventory.count,
                  root.outcomes.allSatisfy({ inventory[$0.piece]?.count == $0.copies }) else {
                throw Problem("Wrong public inventory at \(id)")
            }
            var wins = [JunqiMove](), safe = [JunqiMove]()
            var alternative: JunqiView?
            for move in root.moves {
                var certain = true, loses = false
                func check(_ source: JunqiGame, _ card: JunqiPiece?) throws {
                    let child = try play(source, move)
                    guard let simulated = root.playing(move, revealing: card),
                          simulated.view == child.view(for: child.turn), simulated.moves == legal(child) else {
                        throw Problem("Wrong Flip branch at \(id), \(move)")
                    }
                    if child.result != .win(actor) { certain = false }
                    for reply in legal(child) {
                        replies += 1
                        if try play(child, reply).result == .win(1 - actor) { loses = true }
                    }
                }
                if case let .flip(p) = move, let slot = points.firstIndex(of: p) {
                    for outcome in root.outcomes {
                        guard let source = inventory[outcome.piece]?.first else { throw Problem("Missing card at \(id)") }
                        var cards = deck
                        cards.swapAt(slot, source)
                        let other = try replay(cards)
                        guard other.view(for: actor) == view else { throw Problem("Leaked card at \(id)") }
                        if cards != deck { alternative = other.view(for: actor) }
                        try check(other, outcome.piece)
                        branches += 1
                    }
                } else {
                    try check(game, nil)
                }
                if certain { wins.append(move) }
                if !loses { safe.append(move) }
            }
            func validate(_ action: JunqiMove) throws {
                if !wins.isEmpty && !wins.contains(action) || !safe.isEmpty && !safe.contains(action) {
                    throw Problem("Missed a win or defense at \(id), \(action)")
                }
                switch fixture.goal {
                case .win where wins.contains(action): return
                case .defend where safe.contains(action):
                    if case .move = action { return }
                case .safeFlip where action == .flip(point(45)) && safe.contains(action): return
                case .approach where action == .flip(point(5)): return
                default: break
                }
                throw Problem("Missed \(fixture.goal) at \(id), \(action)")
            }
            for (i, heat) in [ProcessInfo.ThermalState.nominal, .nominal, .serious, .critical].enumerated() {
                let budget = PracticeBudget(thermalState: heat, lowPower: i == 1)
                let begin = DispatchTime.now().uptimeNanoseconds
                guard let answer = policy.choose(budget: budget), !budget.shouldStop else {
                    throw Problem("Exceeded budget at \(id)")
                }
                if wins.isEmpty && answer.revealBranches != covered.count * inventory.count {
                    throw Problem("Incomplete reveal coverage at \(id)")
                }
                times[i].append(DispatchTime.now().uptimeNanoseconds - begin)
                try validate(answer.move)
                if let alternative {
                    let other = PracticeBudget(thermalState: heat, lowPower: i == 1)
                    guard FlipUltimate(view: alternative)?.choose(budget: other) == answer else {
                        throw Problem("Changed choice on an unseen swap at \(id)")
                    }
                    swapped += 1
                }
                for limit in [0, answer.transitions / 2, answer.transitions - 1] {
                    let interrupt = PracticeBudget(thermalState: heat, lowPower: i == 1)
                    guard let partial = policy.choose(budget: interrupt, stopAfter: limit),
                          partial.completedDepth <= answer.completedDepth else { throw Problem("Bad cutoff at \(id)") }
                    try validate(partial.move)
                    probes += 1
                }
            }
            print("Passed", id, "cards", covered.count, "unique", inventory.count)
        }
    }
    for (i, mode) in ["nominal", "low power", "serious", "critical"].enumerated() {
        let sample = times[i].sorted()
        print(mode, "p95 ms", Double(sample[(95 * sample.count - 1) / 100]) / 1e6,
              "max ms", Double(sample.last!) / 1e6)
    }
    print("Passed", 2 * fixtures.count, "Flip positions,", branches, "reveals,", replies,
          "replies,", probes, "cutoffs,", swapped, "equivalent searches")
}
