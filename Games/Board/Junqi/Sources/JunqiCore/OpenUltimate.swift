import BoardKit

/// Perfect information after deployment. Generate and apply all actual
/// moves through the same simulator as the host. No private deal is needed.
struct OpenUltimate {
    struct Decision: Equatable {
        let move: JunqiMove
        let completedDepth: Int
        let transitions: Int
        /// Found an immediate win or examined all root candidates.
        let checkedSafety: Bool
    }

    private let root: JunqiView
    private let seat: Int
    private let flags: [Int]

    init?(view: JunqiView) {
        guard view.variant == .open, !view.deploying, let seat = view.turn, view.viewer == seat,
              let first = view.pieces.firstIndex(of: JunqiPiece(owner: 0, rank: .flag)),
              let second = view.pieces.firstIndex(of: JunqiPiece(owner: 1, rank: .flag)) else { return nil }
        root = view
        self.seat = seat
        flags = [first, second]
    }

    // Practice Expert starts a separate search with its own budget.
    var fallback: JunqiMove? { root.positionalMove(difficulty: .expert) }

    /// First secure an incumbent. The test-only refinement cutoff is an
    /// absolute work count, effective once this bounded step has finished.
    func choose(budget: PracticeBudget = PracticeBudget(), stopAfter: Int = .max) -> Decision? {
        guard !Task.isCancelled, let fallback else { return nil }
        var search = Search(root: root, seat: seat, board: root.board, flags: flags, budget: budget,
                            limit: stopAfter, remaining: budget.limit(12_800), choice: fallback)
        if let position = root.openSimulation() {
            search.run(position)
        }
        return Task.isCancelled ? nil : Decision(move: search.choice, completedDepth: search.completed,
                                                 transitions: search.work, checkedSafety: search.safe)
    }

    private struct Candidate {
        let action: JunqiMove
        let priority: Int
        let repeatCost: Int
    }

    private struct Search {
        let root: JunqiView
        let seat: Int
        let board: JunqiBoard
        let flags: [Int]
        let budget: PracticeBudget
        let limit: Int
        var remaining: Int
        var choice: JunqiMove
        var completed = 0
        var work = 0
        var safe = false
        var preparing = true
        var exposed = [JunqiMove]()

        mutating func play(_ position: JunqiSimulator, _ move: JunqiMove) -> JunqiSimulator? {
            // The first viable move must survive every reply. Reserve a
            // small, bounded scan even when there is no time to improve it.
            // All work is counted. Task cancellation always wins.
            guard !Task.isCancelled, let actor = position.turn,
                  (preparing && work < 4_096) || (work < limit && !budget.shouldStop) else { return nil }
            var child = position
            guard child.play(move, by: actor) else { return nil }
            work += 1
            return child
        }

        /// The deeper search limits branching and extends captures. Never
        /// let those limits hide a one-turn loss (including immobilization).
        mutating func run(_ position: JunqiSimulator) {
            // Scan every root win first so a partial reply search cannot
            // replace a winning fallback with a merely safe move.
            var children = [(JunqiMove, JunqiSimulator)]()
            for move in position.legalPlays {
                guard let next = play(position, move) else { return }
                if next.result == .win(seat) {
                    choice = move
                    safe = true
                    return
                }
                children.append((move, next))
            }
            var viable = 0
            check: for (move, next) in children {
                for reply in next.legalPlays {
                    guard let end = play(next, reply) else { return }
                    if end.result == .win(1 - seat) {
                        exposed.append(move)
                        continue check
                    }
                }
                if viable == 0 {
                    choice = move
                    preparing = false
                }
                viable += 1
            }
            preparing = false
            safe = true
            if viable == 1 { return }
            if viable == 0 { exposed.removeAll() }
            for depth in 1...7 {
                guard let score = search(position, depth: depth, ply: 0, alpha: -200_000, beta: 200_000) else { break }
                completed = depth
                if abs(score) >= 90_000 { break }
            }
        }

        func distance(_ p: Int, _ q: Int) -> Int {
            abs(p / board.columns - q / board.columns) + abs(p % board.columns - q % board.columns)
        }

        func worth(_ rank: JunqiRank, at p: Int, home: Int, distanceToGoal: Int) -> Int {
            if board.headquarters.contains(p) { return 0 }
            guard rank.mobile else { return rank.material }
            var value = rank.material + (13 - distanceToGoal) * (rank == .engineer ? 9 : 5)
            if board.camps.contains(p) { value += 46 }
            if distanceToGoal <= 3 { value += 55 * (4 - distanceToGoal) }
            if distanceToGoal == 1 { value += 300 }
            if distance(p, home) == 1 { value += 36 }
            return value
        }

        func order(_ actor: JunqiView, from p: Int, to t: Int, rank: JunqiRank, seat: Int,
                   before: Int, atRoot: Bool) -> Candidate {
            let move = JunqiMove.move(from: p, to: t)
            let after = distance(t, flags[1 - seat])
            var priority = 12 * (before - after) + rank.strength
            if let victim = actor.pieces[t]?.rank {
                switch JunqiBattle.resolve(rank, against: victim) {
                case .attackerWins: priority += 800 + victim.material
                case .bothRemoved: priority += 300 + victim.material - rank.material
                case .defenderWins: priority -= rank.material
                case .flagCaptured: break
                }
            }
            if after == 1 { priority += 1_200 }
            if board.camps.contains(t) { priority += 85 }
            if board.headquarters.contains(t) { priority -= rank.material }
            if distance(t, flags[seat]) == 1 { priority += 160 }
            var cost = 0
            if atRoot {
                cost = (root.reversedRecentMove(from: p, to: t) ? 65 : 0) + 100 * root.repeatedRoute(from: p, to: t)
                if move == choice { priority += 10_000 }
            }
            return Candidate(action: move, priority: priority - cost, repeatCost: cost)
        }

        /// Negamax with up to two extra plies for captures and defense.
        /// At the move limit always play out the final turn for real.
        mutating func search(_ position: JunqiSimulator, depth: Int, ply: Int, alpha: Int, beta: Int) -> Int? {
            guard remaining > 0, !budget.shouldStop, let actor = position.turn else { return nil }
            remaining -= 1
            let view = position.view(for: actor)
            let enemy = 1 - actor
            let last = position.moveCount == 2 * JunqiGame.movesPerSeat - 1
            let defend = depth <= 0 && depth > -2 && board.points.contains { p in
                view.pieces[p]?.owner == enemy && distance(p, flags[actor]) == 1 &&
                    board.targets(from: p, for: enemy, pieces: view.pieces).contains(flags[actor])
            }
            let capturesOnly = depth <= 0 && !defend && !last
            var moves = [Candidate]()
            var value = 0
            for p in board.points {
                guard let unit = view.pieces[p], let owner = unit.owner, let rank = unit.rank,
                      rank != .flag else { continue }
                let before = distance(p, flags[1 - owner])
                if capturesOnly {
                    let amount = worth(rank, at: p, home: flags[owner], distanceToGoal: before)
                    value += owner == actor ? amount : -amount
                }
                guard owner == actor, rank.mobile else { continue }
                for t in view.targets(from: p) {
                    let move = JunqiMove.move(from: p, to: t)
                    if ply == 0 && exposed.contains(move) { continue }
                    if t == flags[enemy] {
                        guard let child = play(position, move), child.result == .win(actor) else { return nil }
                        return 100_000 - ply
                    }
                    if capturesOnly && (view.pieces[t] == nil || depth <= -2) { continue }
                    moves.append(order(view, from: p, to: t, rank: rank, seat: actor, before: before, atRoot: ply == 0))
                }
            }
            var best = capturesOnly ? value : -200_000
            if best >= beta { return best }
            moves.sort { $0.priority > $1.priority }
            let width = ply == 0 || last || defend ? moves.count : (capturesOnly ? 5 : 13)
            var action: JunqiMove?
            for move in moves.prefix(width) {
                if capturesOnly && move.priority < 0 { continue }
                guard let child = play(position, move.action) else { return nil }
                let score: Int
                switch child.result {
                case let .win(winner): score = winner == actor ? 100_000 - ply : ply - 100_000
                case .draw: score = 0
                case nil:
                    let cost = move.repeatCost
                    guard let reply = search(child, depth: depth - 1, ply: ply + 1,
                                             alpha: -beta - cost, beta: -max(alpha, best) - cost) else { return nil }
                    score = -reply - cost
                }
                if score > best { best = score; action = move.action }
                if best >= beta { break }
            }
            // Commit only complete iterations. The root has a full window.
            if ply == 0, let action { choice = action }
            return best
        }
    }
}
