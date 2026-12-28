/// A route estimate from the acting player's projection. It never applies
/// moves or resolves combat. The simulator evaluates every legal candidate,
/// including moves that have no apparent path on the current board.
struct TeamRoutes {
    private let view: JunqiView
    private let seat: Int
    private let board: JunqiBoard
    private let goals, homes: [Int]
    private let straight, engineer: [Int]

    /// All players can see occupancy. Do not use even the root's own
    /// ranks or flag location to choose the reply policy for another seat.
    static func needsDefense(_ view: JunqiView) -> Bool {
        let board = view.board
        var exits = [Int](repeating: 0, count: view.seatCount)
        for p in board.points {
            guard let owner = view.pieces[p]?.owner else { continue }
            let roads = board.exits(from: p, for: owner, pieces: view.pieces)
            if roads.contains(where: { board.headquarters.contains($0) && view.pieces[$0] != nil }) {
                return true
            }
            if !roads.isEmpty { exits[owner] += 1 }
        }
        // Three apparent exits could belong to mines. Focus on survival
        // when a player might have just one or two mobile pieces left.
        return exits.contains { $0 <= 5 }
    }

    init(view: JunqiView, seat: Int, flags: [[Int]]) {
        self.view = view
        self.seat = seat
        board = view.board
        goals = flags[(seat + 1) % 4] + flags[(seat + 3) % 4]
        homes = flags[seat] + flags[(seat + 2) % 4]
        straight = Self.costs(view, seat: seat, goals: goals, rank: .division)
        engineer = Self.costs(view, seat: seat, goals: goals, rank: .engineer)
    }

    /// Work backwards from the possible enemy flags. A move costs 100.
    /// Charge extra for having to win a battle on the way, especially
    /// for a weak engineer. A blocked or very long route costs 15 moves.
    static func costs(_ view: JunqiView, seat: Int, goals: [Int], rank: JunqiRank) -> [Int] {
        let board = view.board
        let unit = JunqiPiece(owner: seat, rank: rank)
        var position = view.pieces
        var costs = Array(repeating: 1_500, count: position.count)
        var queue = goals
        for p in goals { costs[p] = 0 }
        var cursor = 0
        while cursor < queue.count {
            let p = queue[cursor]
            cursor += 1
            let neighbors: [Int]
            if board.headquarters.contains(p) {
                // HQs have incoming roads only. Nobody can leave one.
                neighbors = board.links.compactMap { link in
                    if link.from == p { return link.to }
                    return link.to == p ? link.from : nil
                }
            } else {
                // Other links are reversible. Reuse the board's movement
                // geometry, including rail bends and occupied camps.
                position[p] = unit
                neighbors = board.targets(from: p, for: seat, pieces: position)
                position[p] = view.pieces[p]
            }
            let occupied = position[p] != nil && costs[p] > 0
            let cost = costs[p] + 100 + (occupied ? (rank == .engineer ? 220 : 65) : 0)
            for t in neighbors where cost < costs[t] && !board.headquarters.contains(t) {
                if let owner = position[t]?.owner, owner % 2 == seat % 2 || board.camps.contains(t) { continue }
                costs[t] = cost
                queue.append(t)
            }
        }
        return costs
    }

    /// Estimate pressure on either wing without assigning the opponent
    /// a specific hidden rank. Only ordinary routes count as exposure.
    private func exposed(from: Int, to: Int) -> Bool {
        if board.camps.contains(to) { return false }
        var position = view.pieces
        position[to] = position[from]
        position[from] = nil
        for p in board.points {
            guard let owner = position[p]?.owner, owner % 2 != seat % 2,
                  board.mayReach(from: p, to: to, turning: false) else { continue }
            position[p] = JunqiPiece(owner: owner, rank: .platoon)
            if board.targets(from: p, for: owner, pieces: position).contains(to) { return true }
        }
        return false
    }

    func priority(_ move: JunqiMove) -> Int {
        guard case let .move(from, to) = move, let rank = view.pieces[from]?.rank else { return 0 }
        let before = board.distance(from, toAny: goals)
        let after = board.distance(to, toAny: goals)
        let home = board.distance(to, toAny: homes)
        let cost = rank == .engineer ? engineer[to] : straight[to]
        let progress = before - after
        var score = 13 * rank.strength * rank.strength - 2 * cost - 20 * after
        score += (rank == .engineer ? 40 : 20) * progress
        if board.camps.contains(to) {
            score += 220
            if home <= 3 { score = max(score, -650 + 120 * rank.strength - 180 * home) }
        }
        if board.camps.contains(from), before > 8 { score -= 240 }
        // Clearing an invader for either teammate can justify moving
        // away from the enemy flags. Bombs can trade even with commanders.
        if view.pieces[to] != nil, home <= 7 {
            score = max(score, -230 * home + rank.strength * 65)
            if rank == .bomb { score += 700 }
        }
        if exposed(from: from, to: to) { score -= 530 - rank.strength * 53 }
        if view.reversedRecentMove(from: from, to: to) { score -= 1_350 }
        return score - 800 * view.repeatedRoute(from: from, to: to)
    }
}

extension JunqiBoard {
    func distance(_ p: Int, toAny goals: [Int]) -> Int {
        goals.map { abs(p / columns - $0 / columns) + abs(p % columns - $0 % columns) }.min() ?? 20
    }
}
