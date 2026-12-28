/// A defensive comparison from the acting seat's projection. A sampled
/// opponent may guess the wrong flag or choose not to attack it. Check
/// which captures it could play before letting the samples decide.
struct TeamSurvival {
    let emergency: Int
    private let exposed: [Bool]

    /// When an option covers all immediate flag attacks, a rollout may
    /// not reopen one. Later threats and immobilization can still be
    /// answered by a partner win, so the complete rotation decides those.
    func admits(_ index: Int) -> Bool {
        exposed[emergency] || !exposed[index]
    }

    init(view: JunqiView, seat: Int, flags: [[Int]], model: HiddenInformation,
         moves: [JunqiMove], preferred: Int) {
        let board = view.board
        let next = (seat + 1) % 4, partner = (seat + 2) % 4
        let turns = 4 * JunqiSimulator.movesPerSeat - view.moveCount
        let armies = model.supportedArmies
        let own = board.points.filter { view.pieces[$0]?.owner == seat }
        let rivals = board.points.filter { view.pieces[$0]?.owner == next }
        // HQs have only direct incoming roads. A root move cannot open
        // a new line to one, but it can remove an attacker. Count a flag
        // placement only once, even when several units could take it.
        func threats(_ owner: Int, _ delay: Int) -> [[Int]] {
            guard turns > delay else { return [] }
            return flags[partner].map { home in
                board.points.filter { point in
                    guard view.pieces[point]?.owner == owner,
                          armies[owner].options[point].contains(where: \.mobile) else { return false }
                    return board.exits(from: point, for: owner, pieces: view.pieces)
                        .contains { $0 == home || flags[seat].contains($0) }
                }
            }
        }
        let immediate = threats(next, 1), later = threats((seat + 3) % 4, 3)
        let oneOrigin = Set(moves.compactMap { move -> Int? in
            if case let .move(from, _) = move { return from }
            return nil
        }).count == 1

        // Compare residual risks in turn order. Before a rotation has
        // finished, do not rely on a future partner victory to save a
        // seat with no legal exits left after the exchange.
        typealias Risk = (immediate: Int, stranded: Int, later: Int, unsheltered: Int)
        func risk(_ move: JunqiMove) -> Risk {
            guard case let .move(from, to) = move, let rank = view.pieces[from]?.rank else {
                return (.max, .max, .max, .max)
            }
            let defenders = view.pieces[to]?.owner.map { armies[$0].options[to] } ?? []
            var counts = [JunqiBattle?: Int]()
            if defenders.isEmpty { counts[nil] = 1 }
            for defender in defenders {
                counts[JunqiBattle.resolve(rank, against: defender), default: 0] += 1
            }
            var early = 0, trapped = 0, late = 0
            for (outcome, weight) in counts where outcome != .flagCaptured {
                var after = view.pieces
                JunqiBattle.apply(outcome, from: from, to: to, on: &after)
                // Immobilizing the next seat ends the game before it can
                // answer, including when we used our last mobile piece.
                guard rivals.contains(where: { p in
                    after[p]?.owner == next && armies[next].options[p].contains(where: \.mobile)
                        && !board.exits(from: p, for: next, pieces: after).isEmpty
                }) else { continue }
                func remaining(_ scenarios: [[Int]], owner: Int) -> Int {
                    scenarios.count { origins in origins.contains { after[$0]?.owner == owner } }
                }
                early += weight * remaining(immediate, owner: next)
                late += weight * remaining(later, owner: (seat + 3) % 4)
                if turns >= 4 {
                    let mobility = TeamMobility(board: board, position: after, seat: seat, origins: own + [to])
                    if !mobility.canPlay { trapped += weight }
                }
            }
            // Each supported rank copy contributes once. These fractions
            // order fallback moves only, not the sampled payoffs.
            let total = max(1, defenders.count)
            func share(_ count: Int) -> Int { count * TeamDefense.full / total }
            return (share(early), share(trapped), share(late), oneOrigin && !board.camps.contains(to) ? 1 : 0)
        }
        let risks = moves.map(risk)
        var best = preferred
        for i in moves.indices where risks[i] < risks[best] { best = i }
        emergency = best
        exposed = risks.map { $0.immediate > 0 }
    }
}
