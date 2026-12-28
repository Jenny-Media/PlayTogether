import Foundation

// Local development experiment only. All rank and route features come
// from the projection of the acting player at the moment of decision.
struct Deal: Decodable {
    struct Game: Decodable {
        let opponent: String
        let team: Int
        let plays: [[Int]]
    }
    let seed: Int
    let armies: [[JunqiRank]]
    let games: [Game]
}

typealias Vector = SIMD32<Float>

struct Examples {
    var actions = [Vector]()
    var samples = [(start: Int, end: Int, label: Int)]()

    mutating func append(_ actor: JunqiView, label: JunqiMove) {
        let start = actions.count
        let position = TeamReply.Position(actor)!
        var chosen: Int?
        for p in actor.board.points where actor.pieces[p]?.owner == position.player {
            for t in actor.targets(from: p) {
                if label == .move(from: p, to: t) { chosen = actions.count }
                let x = position.features(from: p, to: t)
                actions.append(Vector(x) / Float(TeamReply.scale))
            }
        }
        precondition(chosen != nil)
        samples.append((start, actions.count, chosen!))
    }

    // Gradient of the negative log probability of the selected move.
    // Subtract the chosen move's score before exponentiation.
    func evaluate(_ w: Vector) -> (gradient: Vector, accuracy: Float) {
        var gradient = Vector.zero, correct = 0
        for (start, end, label) in samples {
            var scale: Float = 0, sum = Vector.zero, best = start, high: Float = -.infinity
            for k in start..<end {
                let delta = actions[k] - actions[label]
                let value = (delta * w).sum()
                if value > high { high = value; best = k }
                let z = exp(min(50, value))
                scale += z
                sum += delta * z
            }
            if best == label { correct += 1 }
            gradient += sum / scale
        }
        return (gradient, Float(correct) / Float(samples.count))
    }

    func fit() -> Vector {
        var w = Vector.zero, first = w, second = w
        for epoch in 1...140 {
            let gradient = evaluate(w).gradient + 4 * w
            first = first * 0.88 + gradient * 0.12
            second = second * 0.995 + gradient * gradient * 0.005
            let rate: Float = epoch > 90 ? 0.025 : 0.080
            for k in 0..<32 {
                w[k] -= rate * first[k] / (second[k].squareRoot() + 0.0001)
            }
        }
        return w
    }
}

let decoder = JSONDecoder()
var deals = [Deal]()
while let line = readLine() {
    let deal = try decoder.decode(Deal.self, from: Data(line.utf8))
    precondition(deal.seed == 49_501 + deals.count && deal.games.count == 4 && deal.armies.count == 4)
    deals.append(deal)
}
precondition(deals.count == 32)
let models: [TeamReply] = [.opponent, .partner]
var fit = [Examples](repeating: Examples(), count: models.count)
var check = fit

// Preserve the order of the original match files. Both models see the
// first 24 deals during fitting. Only evaluate on the remaining eight.
for (i, level) in ["expert", "ultimate"].enumerated() {
    for deal in deals {
        for team in 0...1 {
            let record = deal.games[i * 2 + team]
            precondition(record.team == team && record.opponent == level)
            var game = JunqiGame(variant: .teamHidden)
            for (seat, army) in deal.armies.enumerated() {
                precondition(game.play(.deploy(army), by: seat))
            }
            for pair in record.plays {
                precondition(pair.count == 2)
                let seat = game.turn!
                let move = JunqiMove.move(from: pair[0], to: pair[1])
                let partner = seat % 2 == team
                if (partner || level == "ultimate") && !TeamRoutes.needsDefense(game.view(for: nil)) {
                    let index = partner ? 1 : 0
                    if deal.seed <= 49_524 {
                        fit[index].append(game.view(for: seat), label: move)
                    } else {
                        check[index].append(game.view(for: seat), label: move)
                    }
                }
                precondition(game.play(move, by: seat))
            }
            precondition(game.result != nil)
        }
    }
}
for i in models.indices {
    let weights = fit[i].fit()
    let rounded = TeamReply.Features((0..<32).map { Int32((weights[$0] * 100).rounded()) })
    let accuracy = check[i].evaluate(Vector(rounded)).accuracy
    print(models[i], "fit", fit[i].samples.count, "check", check[i].samples.count, "accuracy", accuracy)
    print(rounded)
    precondition(rounded == models[i].weights, "Fitted weights changed")
}
