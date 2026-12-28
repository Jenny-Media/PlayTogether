import BoardKit

/// Both seats see the same board and the same multiset of unseen cards.
/// Compare reveals before the draw and choose replies after the draw.
struct FlipUltimate {
    struct Decision: Equatable {
        let move: JunqiMove
        let completedDepth: Int
        let transitions: Int
        let revealBranches: Int
    }

    private let root: FlipPosition
    private let seat: Int

    init?(view: JunqiView) {
        guard let seat = view.turn, let position = FlipPosition(view: view) else { return nil }
        root = position
        self.seat = seat
    }

    /// Always complete the root pass unless cancelled. Both work limits
    /// apply to refinement, charging the root pass against the allowance
    /// even when it has already exhausted the nominal budget.
    func choose(budget: PracticeBudget = PracticeBudget(), stopAfter: Int = .max) -> Decision? {
        var search = Search(root: root, seat: seat, budget: budget, stopAfter: stopAfter)
        guard let move = search.run(), !Task.isCancelled else { return nil }
        return Decision(move: move, completedDepth: search.completed, transitions: search.work,
                        revealBranches: search.branches)
    }

    private struct Candidate {
        let move: JunqiMove
        let cost: Int
        var score: Int
        var losses = 0
        var wins = 0
        var reveal: Bool {
            if case .flip = move { return true }
            return false
        }
    }

    private struct Search {
        let root: FlipPosition
        let seat: Int
        let budget: PracticeBudget
        let stopAfter: Int
        private let board = JunqiBoard(variant: .flip)
        private let win = 32_000
        private let bound = 64_000
        var work = 0, branches = 0, completed = 0
        var preparing = true
        var limit: Int { min(stopAfter, budget.limit(4_800)) }

        mutating func play(_ position: FlipPosition, _ move: JunqiMove, card: JunqiPiece? = nil) -> FlipPosition? {
            guard !Task.isCancelled, preparing || (work < limit && !budget.shouldStop),
                  let child = position.playing(move, revealing: card) else { return nil }
            work += 1
            return child
        }

        func distance(_ p: Int, _ t: Int) -> Int {
            abs(p / board.columns - t / board.columns) + abs(p % board.columns - t % board.columns)
        }

        /// Material still face down belongs to its owner. Its location
        /// and mobility will become useful only when it is uncovered.
        private static let neighbors: [[Int]] = {
            let geometry = JunqiBoard(variant: .flip)
            var points = Array(repeating: [Int](), count: geometry.points.count)
            for link in geometry.links {
                points[link.from].append(link.to)
                points[link.to].append(link.from)
            }
            return points
        }()

        func value(_ position: FlipPosition, for actor: Int) -> Int {
            let view = position.view, cells = view.pieces
            let flags = [0, 1].map { cells.firstIndex(of: JunqiPiece(owner: $0, rank: .flag)) }
            var score = 0
            for card in position.outcomes {
                if let rank = card.piece.rank, rank.mobile {
                    let amount = rank.material * card.copies / 2
                    score += card.piece.owner == actor ? amount : -amount
                }
            }
            for p in board.points {
                guard let unit = cells[p], let owner = unit.owner, let rank = unit.rank else { continue }
                if rank == .flag {
                    score += owner == actor ? -2_000 : 2_000
                    continue
                }
                guard rank.mobile, !board.headquarters.contains(p) else { continue }
                let camp = board.camps.contains(p)
                var worth = rank.material + (camp ? 500 : 0)
                if let flag = flags[1 - owner] {
                    let d = distance(p, flag)
                    worth += max(0, 7 - d) * 45
                    if board.mayReach(from: p, to: flag, turning: rank == .engineer),
                       board.targets(from: p, for: owner, pieces: cells).contains(flag) {
                        worth += camp ? 6_000 : 2_400
                    }
                } else {
                    for q in Self.neighbors[p] where view.isCovered(q) {
                        worth += camp ? 185 : 130
                    }
                }
                if let flag = flags[owner], distance(p, flag) <= 2 {
                    worth += camp ? 600 : 65
                }
                score += owner == actor ? worth : -worth
            }
            return min(win / 2, max(-win / 2, score))
        }

        func order(_ view: JunqiView, from p: Int, to t: Int, rank: JunqiRank, enemyFlag: Int?) -> Int {
            var gain = board.camps.contains(t) ? 90 : 0
            if let victim = view.pieces[t]?.rank {
                switch JunqiBattle.resolve(rank, against: victim) {
                case .attackerWins: gain += victim.material + 180
                case .bothRemoved: gain += victim.material - rank.material + 100
                case .defenderWins: gain -= rank.material
                case .flagCaptured: return win
                }
            }
            if board.headquarters.contains(t) { gain -= rank.material }
            if let flag = enemyFlag {
                gain += 20 * (distance(p, flag) - distance(t, flag))
                if distance(t, flag) == 1 { gain += 650 }
            }
            return gain
        }

        /// With more than one covered card left, the opponent cannot
        /// immobilize us on this turn. Otherwise include the last reveal
        /// and test all possible blockades through the simulator.
        mutating func immediateLoss(_ child: FlipPosition) -> Bool? {
            let view = child.view
            guard let enemy = view.turn else { return false }
            if child.count <= 1 {
                for reply in child.moves {
                    var piece: JunqiPiece?
                    if case .flip = reply { piece = child.outcomes.first?.piece }
                    guard let after = play(child, reply, card: piece) else { return nil }
                    if after.view.result == .win(enemy) { return true }
                }
            } else if let flag = view.pieces.firstIndex(of: JunqiPiece(owner: seat, rank: .flag)) {
                for p in board.points where view.pieces[p]?.owner == enemy && board.mayReach(from: p, to: flag) {
                    if view.targets(from: p).contains(flag) { return true }
                }
            }
            return false
        }

        mutating func assess(_ move: JunqiMove, cost: Int) -> Candidate? {
            var candidate = Candidate(move: move, cost: cost, score: 0)
            let total = max(1, root.count)
            let outcomes = candidate.reveal ? root.outcomes : []
            for i in 0..<max(1, outcomes.count) {
                let card = outcomes.isEmpty ? nil : outcomes[i]
                guard let child = play(root, move, card: card?.piece) else { return nil }
                let copies = card?.copies ?? total
                if card != nil { branches += 1 }
                switch child.view.result {
                case .win:
                    candidate.wins += copies
                    candidate.score += copies * win
                case .draw: break
                case nil:
                    guard let lost = immediateLoss(child) else { return nil }
                    if lost { candidate.losses += copies }
                    candidate.score += copies * (lost ? -win : value(child, for: seat))
                }
            }
            candidate.score = candidate.score / total - candidate.cost
            return candidate
        }

        /// The first flag often decides the race. Prefer revealing from
        /// friendly cover, away from an enemy's next protected attack.
        func control() -> [Int] {
            let view = root.view
            let cells = view.pieces
            let enemy = 1 - seat
            var scores = Array(repeating: 0, count: cells.count)
            // Uncovering an attacker gives the opponent one reply. The
            // search below weighs that reply and every possible card.
            if let flag = cells.firstIndex(of: JunqiPiece(owner: enemy, rank: .flag)) {
                for p in board.points where view.canFlip(p) && board.mayReach(from: p, to: flag) {
                    var copy = cells
                    copy[p] = JunqiPiece(owner: seat, rank: .platoon)
                    if board.targets(from: p, for: seat, pieces: copy).contains(flag) { scores[p] = 1_250 }
                }
                return scores
            }
            guard !cells.contains(JunqiPiece(owner: seat, rank: .flag)) else { return scores }
            // Each covered square blocks rail traffic. For each side,
            // count the routes that could immediately capture a flag
            // there, without clearing any other square.
            var guards = scores
            var reach = scores
            for player in 0...1 {
                var copy = cells
                for p in board.points where view.canFlip(p) {
                    copy[p] = JunqiPiece(owner: 1 - player, rank: .platoon)
                }
                for p in board.points where cells[p]?.owner == player {
                    for t in board.targets(from: p, for: player, pieces: copy) {
                        if player == seat {
                            guards[t] += 1
                        } else {
                            reach[t] += 1
                        }
                    }
                }
            }
            for p in board.points where view.canFlip(p) {
                var score = -1_250 + (guards[p] > 0 ? 1_250 : 0) + 650 * guards[p]
                if board.headquarters.contains(p) { score += 400 }
                for q in Self.neighbors[p] {
                    if board.camps.contains(q) && cells[q] == nil {
                        score -= reach[q] > 0 ? 1_900 : 150
                    } else if cells[q] == nil && reach[q] > 0 {
                        score -= guards[q] > 0 ? 250 : 800
                    } else if view.canFlip(q) && !board.headquarters.contains(q) {
                        score -= guards[q] == 0 ? 320 : 80
                    }
                }
                scores[p] = score
            }
            return scores
        }

        func rootCost(_ move: JunqiMove, control: [Int]) -> Int {
            if case let .flip(p) = move { return -control[p] }
            guard case let .move(p, t) = move else { return 0 }
            let view = root.view
            return (view.reversedRecentMove(from: p, to: t) ? 100 : 0) + 180 * view.repeatedRoute(from: p, to: t)
        }

        mutating func run() -> JunqiMove? {
            var options = [Candidate]()
            let cells = root.view.pieces
            let enemyFlag = cells.contains(JunqiPiece(owner: 1 - seat, rank: .flag))
            let ownFlag = cells.contains(JunqiPiece(owner: seat, rank: .flag))
            // Before either flag is known, further flips rapidly change
            // the plan. Spend the deeper budget on an actual flag race.
            let horizon = (enemyFlag || ownFlag) ? 6 : 2
            let left = 2 * JunqiSimulator.movesPerSeat - root.view.moveCount
            // The fallback still needs the positional and repetition
            // preferences when a deep iteration may not finish.
            let pressure = control()
            for move in root.moves {
                guard let option = assess(move, cost: rootCost(move, control: pressure)) else { return nil }
                if option.wins == max(1, root.count) { return move }
                options.append(option)
            }
            guard let least = options.map(\.losses).min() else { return nil }
            // Only a direct attack on a known flag can justify risking
            // our own flag as the one bad draw. Its actual probability
            // is included in both the initial and refined expectations.
            let canRace = left > 1 + horizon && root.count >= 4 && enemyFlag && !ownFlag &&
                root.outcomes.contains { $0.piece.owner == seat && $0.piece.rank?.mobile == true }
            options.removeAll { item in
                if canRace, case let .flip(p) = item.move, pressure[p] > 0, item.losses == 1 { return false }
                return item.losses != least
            }
            if left <= 2, let best = options.map(\.wins).max() {
                options.removeAll { $0.wins != best }
                return options.first(where: { !$0.reveal })?.move ?? options.first?.move
            }
            options.sort { $0.score > $1.score }
            guard var choice = options.first?.move else { return nil }
            if options.count == 1 { return choice }

            // With at most one card left its identity is public. At the
            // last two turns per player we can compare actual outcomes
            // without assigning any value to a camp or a repeated route.
            if left <= 4 && root.count <= 1 {
                return finish(options, fallback: choice, plies: left)
            }
            preparing = false

            // Keep the best reveal locations and all visible moves.
            // Use identical depths and complete card inventories at the
            // shortlisted locations. Never commit part of an iteration.
            var sites = 0
            options.removeAll { item in
                if item.reveal { sites += 1; return sites > 4 }
                return false
            }
            for depth in 1...horizon {
                var next = options
                for i in options.indices {
                    guard let score = score(options[i], depth: depth) else { return choice }
                    // Only remove the preference once this iteration
                    // reaches the limit. Stable ties retain the earlier order.
                    next[i].score = score - (1 + depth >= left ? 0 : options[i].cost)
                }
                next.sort { $0.score > $1.score }
                options = next
                choice = options[0].move
                completed = depth
                if options[0].score >= win - 12 { break }
            }
            return choice
        }

        /// A narrow proof search with three scores: win, draw, loss.
        /// First secure a non-losing move. Once we have one, looking
        /// for a win is optional and respects the interruption cutoff.
        mutating func finish(_ options: [Candidate], fallback: JunqiMove, plies: Int) -> JunqiMove {
            let safetyLimit = work + budget.limit(65_536)
            var draw: JunqiMove?
            for option in options {
                let ceiling = draw == nil ? safetyLimit : min(stopAfter, safetyLimit)
                guard let child = knownPlay(root, option.move, ceiling: ceiling),
                      let result = outcome(child, actor: 1 - seat, alpha: -1,
                                           beta: draw == nil ? 1 : 0, ceiling: ceiling) else {
                    // Earlier alternatives either lost or secured a draw.
                    // Prefer an unresolved move to a proven loss.
                    return draw ?? option.move
                }
                if result < 0 {
                    completed = plies - 1
                    return option.move
                }
                if result == 0 && draw == nil { draw = option.move }
            }
            completed = plies - 1
            return draw ?? fallback
        }

        mutating func knownPlay(_ position: FlipPosition, _ move: JunqiMove, ceiling: Int) -> FlipPosition? {
            guard work < ceiling, !budget.shouldStop else { return nil }
            if case .flip = move { return play(position, move, card: position.outcomes.first?.piece) }
            return play(position, move)
        }

        mutating func outcome(_ position: FlipPosition, actor: Int, alpha: Int, beta: Int, ceiling: Int) -> Int? {
            switch position.view.result {
            case .win(let winner): return winner == actor ? 1 : -1
            case .draw: return 0
            case nil: break
            }
            var best = -1
            for move in position.moves {
                guard let child = knownPlay(position, move, ceiling: ceiling),
                      let reply = outcome(child, actor: 1 - actor, alpha: -beta, beta: -max(best, alpha),
                                          ceiling: ceiling) else { return nil }
                best = max(best, -reply)
                if best >= beta { break }
            }
            return best
        }

        mutating func score(_ option: Candidate, depth: Int) -> Int? {
            if !option.reveal {
                guard let child = play(root, option.move),
                      let reply = search(child, actor: 1 - seat, depth: depth, ply: 1,
                                         alpha: -bound, beta: bound) else { return nil }
                return -reply
            }
            return chance(root, option.move, actor: seat, depth: depth, ply: 1)
        }

        /// Never carry a cutoff from one public reveal to another.
        mutating func chance(_ position: FlipPosition, _ move: JunqiMove, actor: Int,
                             depth: Int, ply: Int) -> Int? {
            var sum = 0
            for card in position.outcomes {
                guard let child = play(position, move, card: card.piece),
                      let reply = search(child, actor: 1 - actor, depth: depth, ply: ply,
                                         alpha: -bound, beta: bound) else { return nil }
                sum -= card.copies * reply
            }
            return sum / position.count
        }

        /// Extend visible captures and immediate flag threats. In the
        /// interior, expand a second reveal only in small endgames.
        mutating func search(_ position: FlipPosition, actor: Int, depth: Int, ply: Int,
                             alpha: Int, beta: Int) -> Int? {
            let view = position.view
            switch view.result {
            case .win(let winner): return winner == actor ? win - ply : ply - win
            case .draw: return 0
            case nil: break
            }
            let last = view.moveCount + 1 == 2 * JunqiSimulator.movesPerSeat
            let flag = view.pieces.firstIndex(of: JunqiPiece(owner: 1 - actor, rank: .flag))
            let own = view.pieces.firstIndex(of: JunqiPiece(owner: actor, rank: .flag))
            var danger = false
            if let own {
                danger = board.points.contains { p in
                    view.pieces[p]?.owner == 1 - actor && board.mayReach(from: p, to: own) &&
                    board.targets(from: p, for: 1 - actor, pieces: view.pieces).contains(own)
                }
            }
            let extend = danger && depth >= -1
            let quiet = !last && depth <= 0 && !extend
            var moves = [(action: JunqiMove, priority: Int)]()
            for p in board.points where view.pieces[p]?.owner == actor {
                guard let rank = view.pieces[p]?.rank, rank.mobile else { continue }
                for t in view.targets(from: p) {
                    if t == flag { return win - ply - 1 }
                    if quiet && (view.pieces[t] == nil || depth <= -2) { continue }
                    moves.append((.move(from: p, to: t), order(view, from: p, to: t, rank: rank, enemyFlag: flag)))
                }
            }
            if last && position.count > 1 { return 0 }
            let canReveal = (last || !danger) && position.count > 0
            var best = quiet || (canReveal && position.count > 2) ? value(position, for: actor) : -bound
            if best >= beta { return best }
            moves.sort { $0.priority > $1.priority }
            let width = last || danger ? moves.count : (quiet ? 3 : 8)
            for action in moves.prefix(width) {
                guard let child = play(position, action.action),
                      let reply = search(child, actor: 1 - actor, depth: depth - 1, ply: ply + 1,
                                         alpha: -beta, beta: -max(alpha, best)) else { return nil }
                best = max(best, -reply)
                if best >= beta { return best }
            }
            if !quiet && canReveal && position.count <= 2 {
                for p in board.points where view.canFlip(p) {
                    guard let result = chance(position, .flip(p), actor: actor, depth: depth - 1, ply: ply + 1) else {
                        return nil
                    }
                    best = max(best, result)
                    if best >= beta { break }
                }
            }
            return best == -bound ? ply + 2 - win : best
        }
    }
}
