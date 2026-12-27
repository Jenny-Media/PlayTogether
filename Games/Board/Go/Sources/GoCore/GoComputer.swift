import BoardKit

extension GoGame {
    /// Local practice policy. Leave life and death judgments to the human
    /// during scoring. They may edit the proposal or resume before accepting.
    public func computerMove(difficulty requested: BoardDifficulty = .medium) -> GoMove? {
        let difficulty = requested.standardLevel
        guard let side = turn else { return nil }
        if scoring { return .accept }
        if passed { return .pass }

        let n = size.rawValue
        let regions = score.territory
        // Black needs a lead before White's komi. On larger boards, favor
        // expanding over filling a second connection between friendly stones.
        // On 19×19, restore normal connection priority after 241 actions.
        let spaceBonus: Int
        if side == .black && n == 13 {
            spaceBonus = 2
        } else if side == .black && n == 19 && 3 * moves.count < 2 * stones.count {
            spaceBonus = 1
        } else {
            spaceBonus = 0
        }
        var best: Int?
        var value = Int.min
        for p in stones.indices where stones[p] == nil {
            let adjacent = neighbors(p)
            let friends = adjacent.filter { stones[$0] == side }
            let enemies = adjacent.filter { stones[$0] == side.opponent }
            guard friends.count < adjacent.count, let result = placement(p, by: side) else { continue }
            let group = chain(p, on: result.board)
            let liberties = group.boundary.filter { result.board[$0] == nil }
            let captures = result.captured.count
            // Avoid restarting lost fights in long endgames. Extend living
            // groups into neutral space, then focus on captures once the
            // number of actions reaches twice the board area.
            if moves.count >= stones.count && captures == 0 {
                if regions[p] != nil || friends.isEmpty || liberties.count == 1 { continue }
                if moves.count >= 2 * stones.count { continue }
            }
            let edge = min(p / n, n - 1 - p / n, p % n, n - 1 - p % n)
            let line = n == 9 ? 2 : 3
            let corner = abs(min(p / n, n - 1 - p / n) - line) + abs(min(p % n, n - 1 - p % n) - line)
            var weight = captures * 500 + min(edge, line) * 3 - corner + enemies.count * 3

            if difficulty == .easy {
                if liberties.count == 1 { weight -= 100 }
                weight += min(liberties.count, 4) * 2
                if liberties.count == 2 {
                    // Two liberties are especially precarious on a compact board.
                    weight -= n == 9 ? 9 : (n == 13 ? 2 : 1)
                }
            } else {
                // On the small board Medium probes open space near White.
                // Hard prefers to keep attacking stones connected.
                if side == .black && n == 9 && !enemies.isEmpty {
                    if difficulty == .medium {
                        weight += enemies.count * 14 + (friends.isEmpty ? 7 : 0)
                    } else {
                        weight += enemies.count * 16 + (friends.isEmpty ? 0 : 8)
                    }
                }
                // Save friendly chains on their last liberty and threaten
                // adjacent enemy chains. Count a connected group only once.
                var visited = Set<Int>()
                for q in friends where !visited.contains(q) {
                    let old = chain(q, on: stones)
                    visited.formUnion(old.group)
                    if old.boundary.filter({ stones[$0] == nil }).count == 1 && liberties.count > 1 {
                        weight += 240 * old.group.count
                    }
                }
                for q in enemies where result.board[q] != nil && !visited.contains(q) {
                    let enemy = chain(q, on: result.board)
                    visited.formUnion(enemy.group)
                    let remaining = enemy.boundary.filter { result.board[$0] == nil }.count
                    if difficulty == .hard && remaining == 2 && liberties.count >= 3 {
                        weight += 10 + min(6, enemy.group.count)
                    }
                    if remaining == 1 {
                        weight += 45 * enemy.group.count
                    }
                }
                weight += min(liberties.count, 5) * 3
                if liberties.count == 1 { weight -= 200 * group.group.count }
            }
            // On a large board avoid spending quiet turns filling connected space.
            if difficulty != .hard && n > 9 && friends.count >= 2 && enemies.isEmpty {
                weight -= difficulty == .easy ? 2 : 4 + spaceBonus
            }
            if difficulty == .hard {
                if side == .black && n > 9 { weight += enemies.count * (n == 13 ? 2 : 4) }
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
            if regions[p] == side && moves.count > n && captures == 0 && weight < 200 { continue }
            if weight > value { value = weight; best = p }
        }
        return best.map(GoMove.place) ?? .pass
    }
}
