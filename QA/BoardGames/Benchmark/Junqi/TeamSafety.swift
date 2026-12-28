import Foundation
@testable import BoardKit

func rotateTeamPoint(_ point: Int, _ start: Int) -> Int {
    (0..<start).reduce(point) { p, _ in p % 17 * 17 + 16 - p / 17 }
}

/// Reuse the legal endgames in variants.json. The seat order of their
/// deployments stays fixed when the entire game rotates.
func teamSafety(prototype: PrototypeChecks? = nil) throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("variants.json"))
    let cases = try JSONDecoder().decode([VariantCase].self, from: data)
    func replay(_ name: String, _ mode: JunqiVariant, _ start: Int, swaps: [(Int, Int, Int)],
                moves: [[Int]], fromDeployment: Bool = false) throws -> (game: JunqiGame, branch: JunqiSimulator) {
        guard let fixture = cases.first(where: { $0.name == name }), var armies = fixture.armies else {
            throw Problem("Missing team fixture \(name)")
        }
        for (army, a, b) in swaps { armies[army].swapAt(a, b) }
        var game = JunqiGame(variant: mode, startingSeat: start)
        for army in armies {
            guard let seat = game.turn, game.play(.deploy(army), by: seat) else { throw Problem("Invalid army") }
        }
        for m in (fromDeployment ? [] : fixture.moves) + moves {
            guard m.count == 2, let seat = game.turn,
                  game.play(.move(from: rotateTeamPoint(m[0], start), to: rotateTeamPoint(m[1], start)), by: seat) else {
                throw Problem("Invalid \(name) reply at ply \(game.moveCount)")
            }
        }
        guard let branch = game.view(for: game.turn).simulation(armies: armies) else {
            throw Problem("Could not reconstruct a legal team deal")
        }
        let actor = game.view(for: game.turn)
        var rng = DealGenerator(seed: UInt64(1_000 + start))
        guard let sampled = HiddenInformation(view: actor)?.sample(using: &rng),
              sampled.view(for: game.turn) == actor, sampled.legalPlays == branch.legalPlays else {
            throw Problem("Invalid sample for \(name) at ply \(game.moveCount)")
        }
        return (game, branch)
    }

    func check(_ game: JunqiGame, swap: JunqiGame? = nil, expected: JunqiMove? = nil) throws {
        guard let seat = game.turn else { throw Problem("Expected an active game") }
        let view = game.view(for: seat)
        if let prototype {
            try prototype.checkDefense(game, swap: swap, expected: expected)
            return
        }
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
        let variant = prototype?.variant ?? .teamHidden
        let flag = try replay("boxed-brigade", variant, start, swaps: swaps, moves: flagMoves)
        // Only the original placement has a defense against both attackers.
        // Changing a visible partner flag would change the input.
        let swap = variant == .teamHidden
            ? try replay("boxed-brigade", variant, start, swaps: swaps + [(0,1,3)], moves: flagMoves).game : nil
        let trade = JunqiMove.move(from: rotateTeamPoint(261, start), to: rotateTeamPoint(262, start))
        try check(flag.game, swap: swap, expected: trade)
        for mode in [JunqiVariant.teamHidden, .teamOpen] where prototype == nil || mode == prototype?.variant {
            try check(replay("fourth-many-replies", mode, start, swaps: [(2,1,10)], moves: railMoves).game)
        }
    }

    if let prototype {
        // Two intruders threaten the same flag. The commander trade on
        // 264 permits 280→281 before the partner can intervene.
        let simultaneous = [
            [230,247],[107,108],[42,59],[113,112], [212,211],[108,176],[59,42],[112,180],
            [211,212],[176,193],[42,59],[180,197], [212,211],[193,210],[59,42],[197,214],
            [211,212],[210,227],[42,59],[214,231], [212,211],[227,244],[59,42],[231,248],
            [211,212],[244,261],[42,59],[248,265], [212,211],[261,262],[59,42],[150,133],
            [211,212],[262,263],[42,59],[133,150], [212,211],[263,280],[95,180],[265,264],
            [246,263],[138,121],[180,265],[150,133],
        ]
        // The fourth seat threatens the partner's flag. Trading on 262
        // would eliminate the only piece that can move on our next turn.
        let lastBomb = [
            [27,43],[91,108],[212,211],[244,261], [43,59],[108,110],[211,212],[261,262],
            [59,41],[150,133],[212,211],[138,121], [41,40],[133,150],[211,212],[121,138],
            [40,261],[150,133],[212,211],[138,121],
        ]
        for start in 0..<4 {
            let flag = try replay("ally", prototype.variant, start,
                                  swaps: [(0,0,6),(0,1,7),(0,4,9),(0,16,14),(0,20,15),(2,22,20)],
                                  moves: simultaneous, fromDeployment: true)
            let bomb = try replay("boxed-brigade", prototype.variant, start, swaps: [], moves: lastBomb)
            try check(flag.game, expected: .move(from: rotateTeamPoint(263, start), to: rotateTeamPoint(280, start)))
            try check(bomb.game)
        }
    }

    // Exercise the simulator independently of the current policy's choice.
    // In this continuation both hidden deals look identical to seat 2.
    // A later commander trade discloses the real target to seat 1.
    let advance = flagMoves.dropLast(4) + [
        [59,77],[134,133],[212,211],[262,263], [77,95],[265,248],[211,212],[263,280],
        [95,112],[248,231],[212,211],[138,121], [112,114],[61,44],[211,212],[121,138],
        [114,115],[44,61],[212,211],[138,121], [115,116],[61,44],[211,212],[121,138],
        [116,117],[44,61],[212,211],[138,121], [261,263],[61,44],[211,212],[121,138],
    ]
    var observed: JunqiView?
    for flag in [279, 281] {
        let changes = [(2,1,9),(0,12,11),(0,3,9),(0,2,4),(0,11,15)] + (flag == 279 ? [] : [(0,1,3)])
        let position = try replay("boxed-brigade", .teamHidden, 0, swaps: changes, moves: Array(advance))
        if let prototype {
            for start in 0..<4 {
                let rotated = try replay("boxed-brigade", prototype.variant, start, swaps: changes, moves: Array(advance))
                let trade = JunqiMove.move(from: rotateTeamPoint(263, start), to: rotateTeamPoint(280, start))
                try prototype.checkDefense(rotated.game, expected: trade)
                try prototype.checkEarlyDefense(rotated.game, flag: rotateTeamPoint(flag, start))
            }
        }
        var sim = position.branch
        let view = sim.view(for: 2)
        guard observed == nil || observed == view, sim.play(.move(from: 117, to: 134), by: 2),
              sim.view(for: 1).pieces[flag]?.rank == nil, sim.play(.move(from: 231, to: 230), by: 3),
              sim.view(for: 1).pieces[flag]?.rank == .flag, sim.legalPlays.count == 25 else {
            throw Problem("Incorrect flag disclosure after a commander exchange")
        }
        observed = view
        for move in sim.legalPlays {
            var child = sim
            guard child.play(move, by: 0), child.view(for: 1).targets(from: 280).contains(flag),
                  child.play(.move(from: 280, to: flag), by: 1), child.result == .win(1) else {
                throw Problem("Missing public flag capture after \(move)")
            }
        }
    }

    // Both actual layouts correspond to this projection. The sampler must
    // retain both hypotheses until the trade makes the location public.
    guard let observed, let model = HiddenInformation(view: observed) else { throw Problem("No flag model") }
    var rng = DealGenerator(seed: 252)
    var locations = Set<Int>()
    for _ in 0..<32 {
        guard let world = model.sample(using: &rng), world.view(for: 2) == observed,
              let point = world.view(for: 0).pieces.firstIndex(of: JunqiPiece(owner: 0, rank: .flag)) else {
            throw Problem("Lost the partner's flag in a sampled deal")
        }
        locations.insert(point)
    }
    guard locations == [279, 281] else { throw Problem("Lost a possible headquarters") }

    // An intervening move can close the partner's route. Check every
    // response in the exposed and protected branches of the same position.
    let route = railMoves + [
        [108,74],[147,142],[197,146],[61,27], [74,57],[60,43],[195,213],[244,176],
        [57,23],[142,44],[194,193],[27,26],
    ]
    let railway = try replay("fourth-many-replies", .teamHidden, 0, swaps: [(2,1,10)], moves: route)
    if let prototype {
        for start in 0..<4 {
            let rotated = try replay("fourth-many-replies", prototype.variant, start, swaps: [(2,1,10)], moves: route)
            try prototype.checkDefense(rotated.game)
        }
    }
    let root = railway.branch
    for target in [74, 41] {
        var after = root
        guard after.play(.move(from: 23, to: target), by: 2),
              after.legalPlays.count == (target == 74 ? 89 : 99) else { throw Problem("Invalid railway fork") }
        func child(_ parent: JunqiSimulator, _ move: JunqiMove) throws -> JunqiSimulator {
            var branch = parent
            guard let seat = parent.turn, branch.play(move, by: seat) else {
                throw Problem("Advertised an illegal reply \(move)")
            }
            return branch
        }
        let forcing = try after.legalPlays.filter { reply in
            let enemy = try child(after, reply)
            guard enemy.turn == 0 else { throw Problem("Expected partner reply") }
            return try enemy.legalPlays.allSatisfy { answer in
                let partner = try child(enemy, answer)
                if partner.result != nil { return false }
                return try partner.legalPlays.contains { last in
                    // Seat 1 can immobilize seat 2. The host awards that win
                    // to seat 3, the next player after the blocked seat.
                    let end = try child(partner, last)
                    return end.result == .win(3) && !end.view(for: 2).canPlay(2)
                }
            }
        }
        let blocks: [JunqiMove] = [.move(from: 44, to: 144), .move(from: 181, to: 144)]
        guard forcing == (target == 74 ? blocks : []) else { throw Problem("Wrong railway threats \(forcing)") }
    }
    print("Passed simulator checks for both flag placements and both railway branches")
}
