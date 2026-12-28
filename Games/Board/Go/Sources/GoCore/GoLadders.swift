import BoardKit

/// Tactical input for the network. A ladder is a sequence of forced ataris.
/// Read only local escapes and countercaptures. Ko or a cutoff is not proof
/// of capture. These hypothetical boards never become game positions.
struct GoLadders {
    var trapped: [Int] = []
    var attacks: [Int] = []

    private static let adjacent = GoSize.allCases.map { size in
        let game = GoGame(size: size)
        return game.stones.indices.map(game.neighbors)
    }

    init(_ game: GoGame, budget: PracticeBudget) {
        guard let side = game.turn, let index = GoSize.allCases.firstIndex(of: game.size) else { return }
        var reader = LadderReader(neighbors: Self.adjacent[index], budget: budget)
        var seen = [Bool](repeating: false, count: game.stones.count)
        for p in game.stones.indices where !seen[p] {
            guard let defender = game.stones[p] else { continue }
            let chain = reader.chain(at: p, on: game.stones)
            for point in chain.members { seen[point] = true }
            guard chain.liberties.count <= 2 else { continue }
            if reader.remaining <= 0 || budget.shouldStop { break }
            if chain.liberties.count == 1 {
                // In atari, give the defender the first move.
                if reader.caught(p, defender, game.stones) {
                    trapped += chain.members
                }
            } else {
                // With two liberties the attacker must find a forcing move.
                let moves = chain.liberties.filter { point in
                    guard let next = reader.play(point, defender.opponent, game.stones) else { return false }
                    return reader.caught(p, defender, next)
                }
                if !moves.isEmpty {
                    trapped += chain.members
                    if side != defender { attacks += moves }
                }
            }
        }
    }
}

private struct LadderReader {
    typealias Board = [GoSide?]
    let neighbors: [[Int]]
    let budget: PracticeBudget
    var remaining = 512
    private var ko = false
    private var marks: [Int]
    private var stamp = 0

    init(neighbors: [[Int]], budget: PracticeBudget) {
        self.neighbors = neighbors
        self.budget = budget
        marks = Array(repeating: 0, count: neighbors.count)
    }

    // Three liberties suffice to escape. Stop early for temporary groups.
    mutating func chain(at p: Int, on board: Board, limit: Int = .max) -> (members: [Int], liberties: [Int]) {
        stamp += 1
        marks[p] = stamp
        var members = [p], liberties = [Int]()
        var i = 0
        while i < members.count {
            for q in neighbors[members[i]] where marks[q] != stamp {
                marks[q] = stamp
                if board[q] == board[p] { members.append(q) }
                if board[q] == nil {
                    liberties.append(q)
                    if liberties.count == limit { return (members, liberties) }
                }
            }
            i += 1
        }
        return (members, liberties)
    }

    mutating func play(_ p: Int, _ color: GoSide, _ board: Board) -> Board? {
        ko = false
        remaining -= 1
        guard remaining >= 0, board[p] == nil else { return nil }
        var next = board
        next[p] = color
        var removed = 0
        for q in neighbors[p] where next[q] == color.opponent {
            let enemy = chain(at: q, on: next, limit: 1)
            if enemy.liberties.isEmpty {
                removed += enemy.members.count
                for stone in enemy.members { next[stone] = nil }
            }
        }
        if removed == 1 {
            let own = chain(at: p, on: next, limit: 2)
            if own.members.count == 1 && own.liberties.count == 1 {
                ko = true
                return nil
            }
        }
        if removed == 0 && chain(at: p, on: next, limit: 1).liberties.isEmpty { return nil }
        return next
    }

    mutating func caught(_ p: Int, _ color: GoSide, _ board: Board, depth: Int = 0) -> Bool {
        guard remaining > 0, depth < 40, !budget.shouldStop else { return false }
        let target = chain(at: p, on: board, limit: 2)
        guard target.liberties.count == 1 else { return false }
        var escapes = target.liberties
        // A nearby capture can release the chased chain without extending it.
        for stone in target.members {
            for enemy in neighbors[stone] where board[enemy] == color.opponent {
                let group = chain(at: enemy, on: board, limit: 2)
                if group.liberties.count == 1, let reply = group.liberties.first, !escapes.contains(reply) {
                    escapes.append(reply)
                }
            }
        }
        for reply in escapes {
            guard let next = play(reply, color, board) else {
                if ko || remaining <= 0 { return false }
                continue
            }
            let liberties = chain(at: p, on: next, limit: 3).liberties
            if liberties.count >= 3 { return false }
            if liberties.count == 1 { continue }
            var forced = false
            for attack in liberties {
                if let after = play(attack, color.opponent, next),
                   caught(p, color, after, depth: depth + 1) {
                    forced = true
                    break
                }
            }
            if !forced { return false }
        }
        return remaining > 0
    }
}

/// The two preceding ladder maps are shared by siblings. Reconstruct them
/// from the saved move stream once per decision, never once per node.
struct LadderHistory {
    let previous: [Int]
    let earlier: [Int]

    init(_ game: GoGame, budget: PracticeBudget) {
        let index = game.moves.indices.reversed().lazy.filter { game.moves[$0].isPlay }.dropFirst().first
        var past = game.replay(through: index ?? 0)
        earlier = GoLadders(past, budget: budget).trapped
        if let index, let side = past.turn {
            past.play(game.moves[index], by: side)
        }
        previous = GoLadders(past, budget: budget).trapped
    }

    init(adding current: GoLadders, to history: Self) {
        previous = current.trapped
        earlier = history.previous
    }
}
