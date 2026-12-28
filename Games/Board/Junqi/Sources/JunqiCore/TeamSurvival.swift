/// A defensive comparison from the acting seat's projection. A sampled
/// opponent may guess the wrong flag or miss a blockade. Check the
/// possible terminal outcomes before letting the samples decide.
struct TeamSurvival {
    let emergency: Int
    /// Classify our move and the next opponent's opportunity to end
    /// the game. An unresolved risk is not a prediction of defeat.
    enum Outlook { case win, safe, exposed, loss }
    let outlook: [Outlook]
    private let admissible: [Bool]

    /// Preserve certain wins and minimize exposure to an immediate
    /// defeat. A sampled opponent can overlook even a known attacker.
    func admits(_ index: Int) -> Bool { admissible[index] }

    init(view: JunqiView, seat: Int, flags: [[Int]], model: HiddenInformation,
         moves: [JunqiMove], preferred: Int) {
        let board = view.board
        let next = (seat + 1) % 4, partner = (seat + 2) % 4
        let turns = 4 * JunqiSimulator.movesPerSeat - view.moveCount
        let armies = model.supportedArmies
        let own = board.points.filter { view.pieces[$0]?.owner == seat }
        let rivals = board.points.filter { view.pieces[$0]?.owner == next }
        let handover = TeamHandover(board: board, next: next, partner: partner, rivals: rivals,
                                    allies: board.points.filter { view.pieces[$0]?.owner == partner },
                                    army: armies[partner])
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
        typealias Risk = (notWon: Int, immediate: Int, stranded: Int, later: Int, missedWin: Int, unsheltered: Int)
        func risk(_ move: JunqiMove) -> Risk {
            guard case let .move(from, to) = move, let rank = view.pieces[from]?.rank else {
                return (.max, .max, .max, .max, .max, .max)
            }
            let defenders = view.pieces[to]?.owner.map { armies[$0].options[to] } ?? []
            var counts = [JunqiBattle?: Int]()
            if defenders.isEmpty { counts[nil] = 1 }
            for defender in defenders {
                counts[JunqiBattle.resolve(rank, against: defender), default: 0] += 1
            }
            var early = 0, trapped = 0, late = 0, unresolved = 0, chance = counts[.flagCaptured] ?? 0
            for (outcome, weight) in counts where outcome != .flagCaptured {
                var after = view.pieces
                JunqiBattle.apply(outcome, from: from, to: to, on: &after)
                // Immobilizing the next seat ends the game before it can
                // answer, including when we used our last mobile piece.
                let opponent = view.pieces[to]?.owner == next
                    ? armies[next].after(outcome, attacking: to, with: rank) : armies[next]
                let exits = rivals.filter {
                    after[$0]?.owner == next && !board.exits(from: $0, for: next, pieces: after).isEmpty
                }
                guard exits.contains(where: { opponent.options[$0].contains(where: \.mobile) }) else {
                    chance += weight
                    continue
                }
                unresolved += weight
                // A possible blockade is not proof. If we have no further
                // turn, retain a winning chance over an otherwise equal draw.
                if turns < 4 && opponent.canBlockade(at: exits) { chance += weight }
                if turns == 1 { continue }
                func remaining(_ scenarios: [[Int]], owner: Int) -> Int {
                    scenarios.count { origins in origins.contains { after[$0]?.owner == owner } }
                }
                let captures = remaining(immediate, owner: next)
                let layouts = flags[partner].count
                let blockade = captures < layouts ? handover.blockadeRisk(on: after, opponent: opponent) : 0
                early += weight * (captures * TeamDefense.full + (layouts - captures) * blockade)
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
            let shelter = turns >= 4 && oneOrigin && !board.camps.contains(to)
            let exposure = early == 0 ? 0 : max(1, early / total)
            return (unresolved == 0 ? 0 : 1, exposure, share(trapped), share(late),
                    turns < 4 ? share(total - chance) : 0, shelter ? 1 : 0)
        }
        let risks = moves.map(risk)
        var best = preferred
        for i in moves.indices where risks[i] < risks[best] { best = i }
        emergency = best
        let loss = flags[partner].count * TeamDefense.full
        let classes: [Outlook] = risks.map {
            if $0.notWon == 0 { return .win }
            if $0.immediate == 0 { return .safe }
            return $0.immediate == loss ? .loss : .exposed
        }
        outlook = classes
        admissible = risks.map { candidate in
            // Rank support breaks ties between unavoidable risks. For
            // instance, an identified engineer has a bent route in every
            // layout while an unidentified unit might not be an engineer.
            guard candidate.notWon == risks[best].notWon,
                  candidate.immediate == risks[best].immediate else { return false }
            // When the game must end before the partner moves, don't
            // give up a safe winning attempt for a certain draw.
            return turns > 2 || risks[best].missedWin == TeamDefense.full
                || candidate.missedWin < TeamDefense.full
        }
    }
}
