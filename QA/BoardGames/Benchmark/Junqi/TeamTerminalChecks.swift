import Foundation
@testable import BoardKit

/// Check public predictions against legal moves of the live test host.
/// Never pass the host or the opponent's replies to the search.
final class TeamTerminalChecks {
    private(set) var forecasts = 0, answers = 0, endgames = 0, stops = 0

    private func legal(_ view: JunqiView) -> [JunqiMove] {
        view.board.points.flatMap { p in view.targets(from: p).map { .move(from: p, to: $0) } }
    }

    private enum Goal { case defend, win, draw }
    private struct Record: Decodable {
        let name: String
        let seed: UInt64
        let moves: [[Int]]
    }

    func checkOutcomes(_ game: JunqiGame) throws {
        try verify(game, goal: nil, expected: nil)
    }

    private func verify(_ game: JunqiGame, goal: Goal?, expected: JunqiMove?) throws {
        guard let seat = game.turn else { throw Problem("Missing terminal check actor") }
        let actor = game.view(for: seat)
        let moves = legal(actor)
        guard let model = HiddenInformation(view: actor), let fallback = actor.positionalMove(difficulty: .expert),
              let preferred = moves.firstIndex(of: fallback) else { throw Problem("Missing public evidence") }
        let forecast = TeamSurvival(view: actor, seat: seat, flags: actor.flagCandidates(), model: model,
                                    moves: moves, preferred: preferred)
        let context = "\(game.variant) start \(game.startingSeat) ply \(game.moveCount)"
        func won(_ state: JunqiGame) -> Bool {
            guard case let .win(player) = state.result else { return false }
            return player % 2 == seat % 2
        }
        var qualifying = [JunqiMove]()
        for (index, move) in moves.enumerated() {
            var next = game
            guard next.play(move, by: seat) else { throw Problem("Illegal \(move) at \(context)") }
            var loses = false
            var allDraw = next.result == .draw
            if let enemy = next.turn {
                let replies = legal(next.view(for: enemy))
                guard !replies.isEmpty else { throw Problem("No reply at \(context)") }
                allDraw = true
                for reply in replies {
                    var end = next
                    guard end.play(reply, by: enemy) else { throw Problem("Illegal reply at \(context)") }
                    if case .win = end.result, !won(end) { loses = true }
                    if end.result != .draw { allDraw = false }
                    answers += 1
                }
            }
            switch forecast.outlook[index] {
            case .win where !won(next), .loss where !loses, .safe where loses:
                throw Problem("Incorrect \(forecast.outlook[index]) for \(move) at \(context)")
            default: break
            }
            forecasts += 1
            switch goal {
            case .win where won(next), .defend where !loses, .draw where allDraw: qualifying.append(move)
            default: break
            }
        }
        if let expected {
            if goal == .draw {
                guard qualifying == moves else { throw Problem("Expected only draws at \(context)") }
            } else if qualifying != [expected] {
                throw Problem("Expected only \(expected), found \(qualifying) at \(context)")
            }
        }
    }

    private func check(_ game: JunqiGame, goal: Goal, expected: JunqiMove) throws {
        try verify(game, goal: goal, expected: expected)
        let actor = game.view(for: game.turn)
        guard let policy = TeamUltimate(view: actor) else { throw Problem("Missing terminal policy") }
        let context = "\(game.variant) start \(game.startingSeat) ply \(game.moveCount)"
        for heat in [ProcessInfo.ThermalState.nominal, .serious, .critical] {
            for seed in [42, DealGenerator.searchSeed(ply: game.moveCount)] {
                func search(_ limit: Int) throws -> TeamUltimate.Decision {
                    var rng = DealGenerator(seed: seed)
                    let budget = PracticeBudget(thermalState: heat, lowPower: false)
                    guard let result = policy.choose(using: &rng, budget: budget, maxTransitions: limit),
                          !budget.shouldStop, result.move == expected else {
                        throw Problem("Missed \(expected) at \(context), heat \(heat.rawValue), seed \(seed), limit \(limit)")
                    }
                    return result
                }
                let full = try search(.max)
                let budget = PracticeBudget(thermalState: heat, lowPower: false)
                guard full.completedDeals == TeamUltimate.dealLimit(budget), full.transitions > 1 else {
                    throw Problem("Incomplete comparison at \(context)")
                }
                for limit in [0, full.transitions / 4, full.transitions - 1] {
                    let partial = try search(limit)
                    guard partial.transitions == limit, partial.completedDeals < full.completedDeals else {
                        throw Problem("Missed interruption at \(context)")
                    }
                    stops += 1
                }
            }
        }
        endgames += 1
        print("Terminal check", context, goal, expected)
    }

    func run(variant: JunqiVariant, fixtures: [VariantCase]) throws {
        let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let data = try Data(contentsOf: path.appendingPathComponent("team-endgames.json"))
        let records = try JSONDecoder().decode([Record].self, from: data)
        guard let bomb = fixtures.first(where: { $0.name == "last-mobile-bomb" }), let layout = bomb.armies,
              let partner = records.first(where: { $0.name == "partner" }), partner.moves.count == 172,
              let blockade = records.first(where: { $0.name == "blockade" }), blockade.moves.count == 152 else {
            throw Problem("Missing terminal fixtures")
        }
        let board = JunqiBoard(variant: variant)
        func armies(_ record: Record) -> [[JunqiRank]] {
            var rng = DealGenerator(seed: record.seed)
            return (0..<4).map { board.deployment(for: $0, using: &rng) }
        }

        for rotation in 0..<4 {
            func move(_ p: Int, _ t: Int) -> JunqiMove {
                .move(from: rotateTeamPoint(p, rotation), to: rotateTeamPoint(t, rotation))
            }
            func replay(_ armies: [[JunqiRank]], _ moves: [[Int]], delay: Bool = false) throws -> JunqiGame {
                let first = delay ? 1 : 0
                var game = JunqiGame(variant: variant, startingSeat: (rotation + first) % 4)
                func play(_ action: JunqiMove) throws {
                    guard let seat = game.turn, game.play(action, by: seat) else {
                        throw Problem("Invalid terminal fixture at \(game.moveCount), \(action)")
                    }
                }
                guard armies.count == 4 else { throw Problem("Missing army") }
                for i in 0..<4 { try play(.deploy(armies[(first + i) % 4])) }
                if delay {
                    // Return every piece to its starting point and leave
                    // exactly one move after replaying the recorded line.
                    let opening = game.view(for: rotation).pieces
                    for i in 0..<327 {
                        let seat = (first + i) % 4
                        let path = [board.home(for: seat)[18]] + (seat == 0 ? [211, 229] : [rotateTeamPoint(211, seat)])
                        try play(move(path[(i / 4) % path.count], path[(i / 4 + 1) % path.count]))
                    }
                    guard game.view(for: rotation).pieces == opening else { throw Problem("Invalid shuttles") }
                }
                for m in moves {
                    guard m.count == 2 else { throw Problem("Bad move in terminal fixture") }
                    try play(move(m[0], m[1]))
                }
                return game
            }

            // A revealed engineer can remove the partner's last bomb.
            let attack = [[27,43],[91,108],[212,211],[174,144],[43,25],[150,133]]
            try check(replay(layout, bomb.moves + attack), goal: .defend, expected: move(195,144))
            if variant == .teamOpen {
                try check(replay(armies(partner), partner.moves), goal: .defend, expected: move(176,108))
                for delay in [false, true] {
                    try check(replay(armies(blockade), blockade.moves, delay: delay),
                              goal: .win, expected: move(263,246))
                }
            }

            // At ply 478 an attack either captures the flag or draws.
            // A retreat cannot improve either indistinguishable outcome.
            let path = [[103,121],[121,139],[139,157],[120,121],[121,139],[139,155],
                        [104,121],[121,139],[105,123],[106,107],[107,110]]
            let approach = [[27,23],[23,91],[91,108],[108,103],[103,120]]
            var moves = bomb.moves
            for i in 0..<77 {
                let even = i.isMultiple(of: 2)
                moves.append(i < 72 ? (even ? [27,43] : [43,27]) : approach[i - 72])
                moves.append(i == 0 ? [91,92] : even ? [133,150] : [150,133])
                moves.append(even ? [212,211] : [211,212])
                moves.append(i < path.count ? path[i] : even ? [245,244] : [244,245])
            }
            var swap = layout
            swap[1].swapAt(1, 3)
            let chance = try replay(layout, moves), decoy = try replay(swap, moves)
            guard chance.view(for: chance.turn) == decoy.view(for: decoy.turn) else {
                throw Problem("Changed flag projection")
            }
            try check(chance, goal: .win, expected: move(120,119))
            try check(decoy, goal: .draw, expected: move(120,119))
        }
    }
}
