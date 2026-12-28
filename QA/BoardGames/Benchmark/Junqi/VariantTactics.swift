import Foundation

private struct VariantCase: Decodable {
    enum Goal: String, Decodable { case win, defend, approach, safeFlip }
    let name: String
    let goal: Goal
    let armies: [[JunqiRank]]?
    let deck: [String]?
    let moves: [[Int]]

    func check(_ variant: JunqiVariant, start: Int) throws -> Int {
        let board = JunqiBoard(variant: variant)
        func point(_ p: Int) -> Int { start == 0 ? p : (16 - p % 17) * 17 + p / 17 }
        let cards = try (deck ?? []).map { token -> JunqiPiece in
            guard let owner = Int(token.prefix(1)), let rank = JunqiRank(rawValue: String(token.dropFirst())) else {
                throw Problem("Invalid card in \(name)")
            }
            return JunqiPiece(owner: owner, rank: rank)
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
        guard copy == view, let action = copy.computerMove(difficulty: .ultimate) else {
            throw Problem("Failed projected decision in \(name)")
        }

        var count = 0
        func verify(_ game: JunqiGame) throws {
            guard game.view(for: seat) == view else { return }
            guard game.computerMove(difficulty: .ultimate) == action else {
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
            case .defend, .safeFlip:
                if goal == .safeFlip {
                    // Both assignments are possible. A bomb on 59 would
                    // take our flag at 58 on the opponent's very next turn.
                    guard action == .flip(45) else { throw Problem("Exposed flag in \(name)") }
                } else if case .flip = action {
                    throw Problem("Unsafe reveal in \(name)")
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
            for i in layouts.indices where i != 0 && !(variant == .teamOpen && i == 2) {
                for a in 0..<25 {
                    for b in (a + 1)..<25 where layouts[i][a] != layouts[i][b] {
                        var layout = layouts
                        layout[i].swapAt(a, b)
                        if let game = restored([], layout) { try verify(game) }
                    }
                }
            }
        }
        print(name, variant, start, action, "checked", count)
        return count
    }
}

func variantTactics() throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    let data = try Data(contentsOf: path.appendingPathComponent("variants.json"))
    let cases = try JSONDecoder().decode([VariantCase].self, from: data)
    guard !cases.isEmpty, Set(cases.map(\.name)).count == cases.count else { throw Problem("Missing variant cases") }
    var total = 0, checks = 0
    for fixture in cases {
        let variants: [JunqiVariant] = fixture.deck == nil ? [.teamOpen, .teamHidden] : [.flip]
        for variant in variants {
            for start in variant == .flip ? [0] : [0, 3] {
                checks += try fixture.check(variant, start: start)
                total += 1
            }
        }
    }
    print("Passed \(total) Flip and team positions, \(checks) legal layouts")
}
