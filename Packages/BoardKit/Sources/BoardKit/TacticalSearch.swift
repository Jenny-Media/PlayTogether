/// A reversible, perfect-information game with value semantics. Copies must
/// preserve independent histories for adjudication, including repetition.
public protocol TacticalBoard {
    associatedtype Move: Hashable
    associatedtype Position: Hashable
    var position: Position { get }
    var inCheck: Bool { get }
    /// +1 for the side about to play, -1 for its opponent, 0 for a draw.
    var result: Int? { get }
    var evaluation: Int { get }
    func moves(capturesOnly: Bool) -> [Move]
    /// Positive for captures and promotions, zero for quiet moves.
    func priority(_ move: Move) -> Int
    mutating func make(_ move: Move)
    mutating func unmake()
}

/// Iterative deepening with alpha-beta pruning and capture extensions.
/// A cached move improves ordering only. Reusing a score reached through
/// different histories could make a repeated check look like a win.
public struct TacticalSearch<Board: TacticalBoard> {
    private var board: Board
    private let budget: PracticeBudget
    private let deadline: ContinuousClock.Instant?
    private var remaining: Int
    private var preferred = [Board.Position: Board.Move]()
    private var history = [Board.Move: Int]()
    private var killers = [Int: Board.Move]()
    private let mate = 100_000

    /// A game can impose an earlier deadline. The normal practice limits
    /// and task cancellation always apply, including during reply screening.
    public init(_ board: Board, nodes: Int, budget: PracticeBudget = PracticeBudget(),
                deadline: ContinuousClock.Instant? = nil) {
        self.board = board
        self.budget = budget
        self.deadline = deadline
        remaining = budget.limit(nodes)
    }

    private var shouldStop: Bool {
        budget.shouldStop || (deadline.map { ContinuousClock.now >= $0 } ?? false)
    }

    public mutating func choose() -> Board.Move? {
        guard board.result == nil, !Task.isCancelled else { return nil }
        let position = board.position
        // A single capture extension can use the whole first iteration on a
        // hot device. Check terminal moves before extending any line.
        let legal = board.moves(capturesOnly: false)
        var draw: Board.Move?
        var candidates = [(move: Board.Move, score: Int, child: Board)]()
        for move in legal {
            guard remaining > 0, !shouldStop else {
                return Task.isCancelled ? nil : (draw ?? candidates.first?.move ?? move)
            }
            remaining -= 1
            // Reuse these positions for reply checks. At the smallest budgets
            // visiting each root move twice can exhaust the search on its own.
            var child = board
            child.make(move)
            let result = child.result
            if result == -1 { return Task.isCancelled ? nil : move }
            if result == 1 { continue }
            if result == 0 && draw == nil { draw = move }
            candidates.append((move, result == 0 ? 0 : -child.evaluation, child))
        }
        // A mating reply often refutes many moves. Try it first on each new
        // board, but only if still legal. Never keep a refuted fallback while
        // an alternative remains unchecked.
        var threats = Set<Board.Move>()
        var choice: Board.Move?
        screening: for candidate in candidates.sorted(by: { $0.score > $1.score }) {
            switch checkReplies(on: candidate.child, threats: threats) {
            case .safe:
                choice = candidate.move
                break screening
            case .refuted(let reply):
                threats.insert(reply)
            case .incomplete:
                return Task.isCancelled ? nil : (draw ?? candidate.move)
            }
        }
        // If every move loses, prefer one that does not lose on this ply.
        guard var best = choice else {
            return Task.isCancelled ? nil : (candidates.first?.move ?? legal.first)
        }
        for depth in 1...10 {
            guard !shouldStop else { break }
            guard let value = search(depth: depth, ply: 0, alpha: -mate, beta: mate) else { break }
            // At depth one a quiet mating reply can be outside the capture
            // search. Deeper completed iterations already cover every reply.
            if let move = preferred[position], move != best {
                if depth > 1 {
                    best = move
                } else if let candidate = candidates.first(where: { $0.move == move }),
                          case .safe = checkReplies(on: candidate.child, threats: threats) {
                    best = move
                }
            }
            if abs(value) >= mate - 32 { break }
        }
        if Task.isCancelled { return nil }
        return best
    }

    private enum ReplyStatus {
        case safe, refuted(Board.Move), incomplete
    }

    private mutating func checkReplies(on child: Board, threats: Set<Board.Move>) -> ReplyStatus {
        if child.result != nil { return .safe } // Only draws are retained.
        guard remaining > 0, !shouldStop else { return .incomplete }
        var board = child
        var replies = board.moves(capturesOnly: false)
        if !threats.isEmpty {
            replies.sort { threats.contains($0) && !threats.contains($1) }
        }
        for reply in replies {
            guard remaining > 0, !shouldStop else { return .incomplete }
            remaining -= 1
            board.make(reply)
            let lost = board.result == -1
            board.unmake()
            if lost { return .refuted(reply) }
        }
        return .safe
    }

    private mutating func search(depth: Int, ply: Int, alpha: Int, beta: Int) -> Int? {
        guard remaining > 0 else { return nil }
        remaining -= 1
        if remaining.isMultiple(of: 32) && shouldStop { return nil }
        if let result = board.result { return result * (mate - ply) }
        let quiet = depth <= 0 && !board.inCheck
        var best = alpha
        if quiet || depth <= -6 {
            let score = board.evaluation
            if score >= beta || depth <= -6 { return score }
            best = max(best, score)
        }

        let key = board.position
        let hint = depth > 0 ? preferred[key] : nil
        let killer = killers[ply]
        var ordered = [(move: Board.Move, rank: Int, tactical: Bool)]()
        for move in board.moves(capturesOnly: quiet) {
            let gain = board.priority(move)
            let rank: Int
            if move == hint { rank = 1_000_000 }
            else if gain > 0 { rank = 100_000 + gain }
            else if move == killer { rank = 50_000 }
            else { rank = min(history[move, default: 0], 49_999) }
            ordered.append((move, rank, gain > 0))
        }
        ordered.sort { $0.rank > $1.rank }
        var bestMove: Board.Move?
        for entry in ordered {
            board.make(entry.move)
            let reply = search(depth: depth - 1, ply: ply + 1, alpha: -beta, beta: -best)
            board.unmake()
            guard let reply else { return nil }
            if -reply > best {
                best = -reply
                bestMove = entry.move
            }
            if best >= beta {
                if depth > 0 && !entry.tactical {
                    killers[ply] = entry.move
                    history[entry.move, default: 0] += depth * depth
                }
                break
            }
        }
        if depth > 0, let bestMove { preferred[key] = bestMove }
        return best
    }
}
