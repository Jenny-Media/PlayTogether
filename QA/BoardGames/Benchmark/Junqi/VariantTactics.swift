import Foundation

struct VariantCase: Decodable {
    enum Goal: String, Decodable { case win, defend, approach, safeFlip, coverFlag, intercept, stayMobile }
    let name: String
    let goal: Goal
    let mode: JunqiVariant?
    let defense: [Int]?
    let armies: [[JunqiRank]]?
    let deck: [String]?
    let moves: [[Int]]

    func check(_ variant: JunqiVariant, start: Int, prototype: PrototypeChecks? = nil,
               matchHeat: ProcessInfo.ThermalState? = nil) throws -> Int {
        let board = JunqiBoard(variant: variant)
        func point(_ p: Int) -> Int { rotateTeamPoint(p, start) }
        let cards = try (deck ?? []).map { token -> JunqiPiece in
            guard let owner = Int(token.prefix(1)), let rank = JunqiRank(rawValue: String(token.dropFirst())) else {
                throw Problem("Invalid card in \(name)")
            }
            return JunqiPiece(owner: owner, rank: rank)
        }
        // Validate the imported inventory before using the trusted host
        // initializer. Subsequent swaps preserve this same multiset.
        guard JunqiSimulator(variant: variant, startingSeat: start, deck: cards) != nil else {
            throw Problem("Invalid deck in \(name)")
        }
        let layouts = armies ?? []
        func restored(_ deal: [JunqiPiece], _ layout: [[JunqiRank]]) -> JunqiGame? {
            var game = JunqiGame(variant: variant, startingSeat: start, deck: deal)
            for army in layout {
                guard let seat = game.turn, game.play(.deploy(army), by: seat) else { return nil }
            }
            for m in moves {
                guard let seat = game.turn, (1...2).contains(m.count) else { return nil }
                let action: JunqiMove = m.count == 1 ? .flip(m[0]) : .move(from: point(m[0]), to: point(m[1]))
                guard game.play(action, by: seat) else { return nil }
            }
            return game
        }
        guard let root = restored(cards, layouts), let seat = root.turn, !root.deploying else {
            throw Problem("Invalid position \(name)")
        }
        let data = try JSONEncoder().encode(root)
        let host = try JSONDecoder().decode(JunqiGame.self, from: data)
        let view = host.view(for: seat)
        let copy = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(view))
        func decide(_ actor: JunqiView) throws -> JunqiMove? {
            if let prototype {
                if let matchHeat {
                    return try prototype.move(actor, thermal: matchHeat,
                                              seed: DealGenerator.searchSeed(ply: actor.moveCount))
                }
                return try prototype.move(actor)
            }
            return actor.computerMove(difficulty: .ultimate)
        }
        guard copy == view, let action = try decide(copy) else {
            throw Problem("Failed projected decision in \(name)")
        }

        if let prototype, matchHeat == nil { try prototype.terminal.checkOutcomes(host) }
        if let prototype, matchHeat == nil, goal == .stayMobile || goal == .defend {
            try prototype.checkEarlySurvival(host, name: name)
        }
        if let prototype, matchHeat == nil, goal == .coverFlag || goal == .intercept {
            // The full move is also checked against the required
            // interception and every indistinguishable host layout below.
            try prototype.checkInterception(copy, expected: action, name: name)
            // A weaker capture might work on the recorded layout but
            // leave more supported defender ranks alive.
            for seed in [UInt64(42), 1, 2, 3, 4] {
                guard try prototype.move(copy, thermal: .critical, seed: seed) == action else {
                    throw Problem("Changed interception in \(name), start \(start), seed \(seed)")
                }
            }
        }
        var count = 0
        func verify(_ game: JunqiGame) throws {
            guard game.view(for: seat) == view else { return }
            // Every retained layout has the same input. Repeat the more
            // expensive prototype search on the first alternative, then
            // test the chosen move against every equivalent host layout.
            if prototype != nil {
                if count == 1, try decide(game.view(for: seat)) != action {
                    throw Problem("Seeded decision changed in \(name)")
                }
            } else if game.computerMove(difficulty: .ultimate) != action {
                throw Problem("Decision changed under identical projection in \(name)")
            }
            if variant.seatCount == 4 { try checkTeamEvidence(game, action: action) }
            var next = game
            guard next.play(action, by: seat) else { throw Problem("Illegal move in \(name)") }
            switch goal {
            case .win:
                guard case let .win(s) = next.result, s % 2 == seat % 2 else {
                    throw Problem("Missed win in \(name) with \(action)")
                }
            case .coverFlag, .intercept, .stayMobile:
                if goal == .stayMobile {
                    let pieces = next.view(for: seat).pieces
                    guard board.points.contains(where: {
                        !board.targets(from: $0, for: seat, pieces: pieces).isEmpty
                    }) else { throw Problem("Lost our last move in \(name) with \(action)") }
                } else {
                    guard let defense, defense.count == 2,
                          action == .move(from: point(defense[0]), to: point(defense[1])) else {
                        throw Problem("Missed flag defense in \(name) with \(action)")
                    }
                    if goal == .coverFlag && next.view(for: seat).pieces[point(defense[1])] != nil {
                        throw Problem("Expected bomb trade in \(name)")
                    }
                }
                // The hidden ranks can change the outcome elsewhere on the
                // board. Check the full reply cycle on the recorded deal.
                if count == 0 { try verifyDefense(next, team: seat % 2) }
            case .defend, .safeFlip:
                if goal == .safeFlip {
                    // Both assignments are possible. A bomb on 59 would
                    // take our flag at 58 on the opponent's very next turn.
                    guard action == .flip(45) else { throw Problem("Exposed flag in \(name)") }
                } else if case .flip = action {
                    throw Problem("Unsafe reveal in \(name)")
                }
                // On the recorded team layout the partner must
                // also have an answer through the fourth player's turn.
                // Still check immediate defeats on every equivalent deal.
                if prototype != nil && goal == .defend && count == 0 {
                    try verifyDefense(next, team: seat % 2)
                }
                if let enemy = next.turn {
                    let rival = next.view(for: enemy)
                    for p in board.points {
                        var replies = rival.targets(from: p).map { JunqiMove.move(from: p, to: $0) }
                        if rival.canFlip(p) { replies.append(.flip(p)) }
                        for reply in replies {
                            var end = next
                            guard end.play(reply, by: enemy) else { throw Problem("Illegal reply") }
                            if case let .win(s) = end.result, s % 2 != seat % 2 {
                                throw Problem("\(name) \(action) loses to \(reply)")
                            }
                        }
                    }
                }
            case .approach:
                guard action == .flip(5) else { throw Problem("Missed flag approach") }
            }
            count += 1
        }
        try verify(host)
        // Try every swap of the first unseen card with another unseen card,
        // or swap pairs of deployment slots separately in each masked army.
        if variant == .flip {
            let homes = board.home(for: 0) + board.home(for: 1)
            let covered = homes.indices.filter { view.canFlip(homes[$0]) }
            if let first = covered.first {
                for i in covered where cards[i] != cards[first] {
                    var deal = cards
                    deal.swapAt(first, i)
                    if let game = restored(deal, []) { try verify(game) }
                }
            }
        } else {
            for i in layouts.indices {
                let owner = (start + i) % 4
                if owner == seat || (variant == .teamOpen && owner % 2 == seat % 2) { continue }
                for a in 0..<25 {
                    for b in (a + 1)..<25 where layouts[i][a] != layouts[i][b] {
                        var layout = layouts
                        layout[i].swapAt(a, b)
                        if let game = restored([], layout) { try verify(game) }
                    }
                }
            }
        }
        if prototype != nil && count < 2 { throw Problem("Missing equivalent layout in \(name)") }
        print(name, variant, start, action, "checked", count)
        return count
    }
}

/// A defense must survive every next-seat reply on the recorded board.
/// For each reply the partner needs at least one move that avoids a win
/// by the fourth seat. Use the host rules, independent of the evaluator.
func verifyDefense(_ game: JunqiGame, team: Int) throws {
    func anyMove(_ state: JunqiGame, satisfying test: (JunqiGame) throws -> Bool) throws -> Bool {
        guard let player = state.turn else { return false }
        let view = state.view(for: player)
        for p in view.board.points {
            for t in view.targets(from: p) {
                var after = state
                guard after.play(.move(from: p, to: t), by: player) else { throw Problem("Illegal team reply") }
                if try test(after) { return true }
            }
        }
        return false
    }
    func lost(_ state: JunqiGame) -> Bool {
        if case let .win(winner) = state.result { return winner % 2 != team }
        return false
    }
    guard game.turn != nil else { throw Problem("Expected a playable defense") }
    let forced = try anyMove(game) { reply in
        if reply.result != nil { return lost(reply) }
        return try !anyMove(reply) { answer in
            if answer.result != nil { return !lost(answer) }
            return try !anyMove(answer, satisfying: lost)
        }
    }
    if forced { throw Problem("Defense allows a forced loss before our next turn") }
}

func variantTactics() throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("variants.json"))
    let cases = try JSONDecoder().decode([VariantCase].self, from: data)
    guard !cases.isEmpty, Set(cases.map(\.name)).count == cases.count else { throw Problem("Missing variant cases") }
    var total = 0, checks = 0
    for fixture in cases {
        let variants: [JunqiVariant] = fixture.deck == nil ? [.teamOpen, .teamHidden] : [.flip]
        if let mode = fixture.mode, !variants.contains(mode) { throw Problem("Wrong mode for \(fixture.name)") }
        for variant in variants where fixture.mode == nil || fixture.mode == variant {
            for start in variant == .flip ? [0] : [0, 3] {
                checks += try fixture.check(variant, start: start)
                total += 1
            }
        }
    }
    print("Passed \(total) Flip and team positions, \(checks) legal layouts")
}
