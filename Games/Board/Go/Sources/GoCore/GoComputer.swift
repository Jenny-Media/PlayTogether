import BoardKit

extension GoGame {
    /// Local practice policy. Leave life and death judgments to the human
    /// during scoring. They may edit the proposal or resume before accepting.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> GoMove? {
        guard let side = turn else { return nil }
        if scoring { return .accept }
        if passed { return difficulty == .ultimate ? replyToPass(side) : .pass }
        if difficulty == .ultimate { return searchMove() }
        if difficulty == .easy { return localMove(difficulty, side: side).move }
        guard !Task.isCancelled else { return nil }
        let local = localMove(difficulty, side: side)
        if local.move == .pass { return .pass }
        // Use the network when one legal move stands out. Keep the local
        // policy's stopping rule and its choice when the alternatives are close.
        let thresholds: (medium: Float, hard: Float, expert: Float)
        switch size {
        case .nine: thresholds = (0.82, 0.69, 0.60)
        case .thirteen: thresholds = (0.92, 0.68, 0.61)
        case .nineteen: thresholds = (0.90, 0.56, 0.46)
        }
        let minimum = difficulty == .medium ? thresholds.medium :
            (difficulty == .hard ? thresholds.hard : thresholds.expert)
        let suggestion = policyMove(minimumPrior: minimum)
        guard !Task.isCancelled else { return nil }
        // The network checks legality, but a legal play can still restart
        // a lost fight. Keep the local choice if the top placement was excluded.
        if case .place(let p) = suggestion, let points = local.endgamePoints, !points.contains(p) {
            return local.move
        }
        return suggestion ?? local.move
    }

    private func localMove(_ difficulty: BoardDifficulty, side: GoSide) -> (move: GoMove, endgamePoints: Set<Int>?) {
        let advanced = difficulty == .hard || difficulty == .expert
        let n = size.rawValue
        let regions = score.territory
        // Black must overcome komi. Contact is urgent on 9×9, but a
        // premature fight on the larger boards can cost open territory.
        let blackContact: Int
        switch (difficulty, size) {
        case (.easy, .nine): blackContact = 6
        case (.easy, .thirteen), (.easy, .nineteen): blackContact = 3
        case (.medium, .nine): blackContact = 21
        case (.medium, .thirteen): blackContact = 9
        case (.medium, .nineteen):
            // Once space is scarce, leave some room for connections.
            blackContact = playCount < stones.count / 2 ? 3 : 2
        case (.hard, .nine): blackContact = 19
        case (.hard, .thirteen):
            blackContact = playCount < stones.count / 4 ? 15 : 14
        case (.hard, .nineteen): blackContact = 8
        case (.expert, .nine): blackContact = 16
        case (.expert, .thirteen): blackContact = 19
        case (.expert, .nineteen): blackContact = 15
        case (.ultimate, _): preconditionFailure("Use search for Ultimate")
        }
        // Easy White can rely more on open space and komi on small boards.
        // Captures and liberties are still rewarded separately.
        let whiteContact: Int
        switch (difficulty, size) {
        case (.easy, .nine): whiteContact = 0
        case (.easy, .thirteen): whiteContact = playCount < stones.count / 3 ? 2 : 3
        case (.expert, _): whiteContact = n == 13 ? 12 : 6
        default: whiteContact = 3
        }
        let contact = side == .black ? blackContact : whiteContact
        let expansion = n == 9 ? 4 : (n == 13 ? 5 : (side == .black ? 3 : 2))
        let rescue = n == 9 ? 24 : (n == 13 ? 5 : 4)
        let reinforcement = side == .black ? (n == 13 ? 8 : 5) : 2

        // Index each chain once per decision. A non-capturing placement simply
        // joins adjacent friends and removes one liberty from each opponent.
        var ids = Array(repeating: -1, count: stones.count)
        var chains: [(size: Int, liberties: Set<Int>)] = []
        for p in stones.indices where stones[p] != nil && ids[p] == -1 {
            let (members, boundary) = chain(p, on: stones)
            for q in members { ids[q] = chains.count }
            chains.append((members.count, boundary.filter { stones[$0] == nil }))
        }
        // Black needs a lead before White's komi. On larger boards, favor
        // expanding over filling a second connection between friendly stones.
        // On 19×19, restore normal connection priority after 241 plays.
        let spaceBonus: Int
        if side == .black && n == 13 {
            spaceBonus = 2
        } else if side == .black && n == 19 && 3 * playCount < 2 * stones.count {
            spaceBonus = 1
        } else {
            spaceBonus = 0
        }
        var best: Int?
        var value = Int.min
        // Before the endgame the network may choose any legal placement.
        var endgamePoints: Set<Int>? = playCount >= stones.count ? [] : nil
        for p in stones.indices where stones[p] == nil {
            let adjacent = neighbors(p)
            let friends = adjacent.filter { stones[$0] == side }
            let enemies = adjacent.filter { stones[$0] == side.opponent }
            guard friends.count < adjacent.count else { continue }
            let allies = Set(friends.map { ids[$0] })
            let opponents = Set(enemies.map { ids[$0] })
            var liberties = Set(adjacent.filter { stones[$0] == nil })
            var groupSize = 1
            let captures = opponents.reduce(0) { sum, id in
                sum + (chains[id].liberties.count == 1 ? chains[id].size : 0)
            }
            if captures == 0 {
                for id in allies {
                    groupSize += chains[id].size
                    // All heuristics saturate at eight liberties after removing p.
                    if liberties.count <= 8 { liberties.formUnion(chains[id].liberties) }
                }
                liberties.remove(p)
                guard !liberties.isEmpty else { continue }
                // Avoid offering the whole joined chain on the next turn.
                // Captures are evaluated separately because they can open liberties.
                if difficulty == .expert && liberties.count == 1 { continue }
            } else {
                // Captures can open liberties along the whole merged chain.
                guard let result = placement(p, by: side) else { continue }
                let joined = chain(p, on: result.board)
                groupSize = joined.group.count
                liberties = joined.boundary.filter { result.board[$0] == nil }
            }
            // Avoid restarting lost fights in long endgames. Extend living
            // groups into neutral space, then focus on captures once the
            // number of plays reaches twice the board area.
            if endgamePoints != nil {
                if captures == 0 {
                    guard playCount < 2 * stones.count, regions[p] == nil,
                          !friends.isEmpty, liberties.count >= 2 else { continue }
                }
                endgamePoints?.insert(p)
            }
            let edge = min(p / n, n - 1 - p / n, p % n, n - 1 - p % n)
            let line = n == 9 ? 2 : 3
            let corner = abs(min(p / n, n - 1 - p / n) - line) + abs(min(p % n, n - 1 - p % n) - line)
            var weight = captures * 500 + min(edge, line) * 3 - corner
            weight += enemies.count * contact

            if difficulty == .easy {
                // Temper Black's contact bonus when starting a fight without support.
                if size == .nine, side == .black, !enemies.isEmpty, friends.isEmpty { weight -= 2 }
                if liberties.count == 1 { weight -= 100 }
                weight += min(liberties.count, 4) * 2
                if liberties.count == 2 {
                    // Two liberties are especially precarious on a compact board.
                    weight -= n == 9 ? 9 : (n == 13 ? 2 : 1)
                }
            } else {
                if side == .black && n == 9 && !enemies.isEmpty {
                    // Medium probes new space. Hard and Expert prefer support.
                    if difficulty == .medium && friends.isEmpty { weight += 7 }
                    if advanced && !friends.isEmpty { weight += 8 }
                }
                if liberties.count >= 3 {
                    let open = adjacent.count - friends.count - enemies.count
                    if difficulty == .expert { weight += expansion * open }
                    if difficulty == .medium && n == 9 && side == .black { weight += 2 * open }
                }
                // Save friendly chains on their last liberty and threaten
                // adjacent enemy chains. Count a connected group only once.
                for id in allies {
                    let old = chains[id]
                    if old.liberties.count == 1 && liberties.count > 1 {
                        weight += 240 * old.size
                    } else if difficulty == .expert && liberties.count >= 4 {
                        // Reinforce before a forcing attack. Cap the bonus so a large
                        // chain does not outweigh an immediate capture elsewhere.
                        if old.liberties.count == 2 { weight += rescue * min(4, old.size) }
                        if old.liberties.count == 3 { weight += reinforcement * min(6, old.size) }
                    }
                }
                for id in opponents {
                    let enemy = chains[id]
                    let remaining = enemy.liberties.count - 1
                    if advanced && remaining == 2 && liberties.count >= 3 {
                        weight += 10 + min(6, enemy.size)
                    }
                    if remaining == 1 { weight += 45 * enemy.size }
                }
                weight += min(liberties.count, 5) * 3
                if liberties.count == 1 { weight -= 200 * groupSize }
            }
            // On a large board avoid spending quiet turns filling connected space.
            if !advanced && n > 9 && friends.count >= 2 && enemies.isEmpty {
                weight -= difficulty == .easy ? 2 : 4 + spaceBonus
            }
            if advanced {
                // Only a group on its last liberty can be taken in a single reply.
                if liberties.count == 1, let reply = liberties.first {
                    var after = self
                    after.play(.place(p), by: side)
                    if let response = after.placement(reply, by: side.opponent) {
                        weight -= 500 * response.captured.count
                    }
                }
                if liberties.count == 2 { weight -= 30 }
                weight += min(liberties.count, 8) * 3
                if friends.count >= 2 && enemies.isEmpty { weight -= 15 }
            }
            if regions[p] == side && playCount > n && captures == 0 && weight < 200 { continue }
            // Validate improving candidates against superko before selecting them.
            if weight > value, canPlace(p) { value = weight; best = p }
        }
        return (best.map(GoMove.place) ?? .pass, endgamePoints)
    }
}
