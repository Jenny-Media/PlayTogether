/// A reversible, perfect-information game. The game adjudicates real history,
/// including repetition, even at the search horizon.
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
    private var remaining: Int
    private var preferred = [Board.Position: Board.Move]()
    private var history = [Board.Move: Int]()
    private var killers = [Int: Board.Move]()
    private let mate = 100_000

    public init(_ board: Board, nodes: Int) {
        self.board = board
        let budget = PracticeBudget()
        self.budget = budget
        remaining = budget.limit(nodes)
    }

    public mutating func choose() -> Board.Move? {
        guard board.result == nil, !Task.isCancelled else { return nil }
        let position = board.position
        // A single capture extension can use the whole first iteration on a
        // hot device. Check terminal moves before extending any line.
        let legal = board.moves(capturesOnly: false)
        var choice: Board.Move?
        var candidates = [(move: Board.Move, score: Int)]()
        for move in legal {
            guard remaining > 0, !budget.shouldStop else { break }
            remaining -= 1
            board.make(move)
            let result = board.result
            if result == nil || result == 0 {
                candidates.append((move, result == 0 ? 0 : -board.evaluation))
            }
            board.unmake()
            if result == -1 { return Task.isCancelled ? nil : move }
            if choice == nil && result != 1 { choice = move }
        }
        // Verify a fallback before an expensive extension can consume the
        // budget. Try the most promising static positions first.
        for candidate in candidates.sorted(by: { $0.score > $1.score }) {
            guard remaining > 0, !budget.shouldStop else { break }
            if survivesReply(candidate.move) {
                choice = candidate.move
                break
            }
        }
        for depth in 1...10 {
            guard !budget.shouldStop else { break }
            guard let value = search(depth: depth, ply: 0, alpha: -mate, beta: mate) else { break }
            // At depth one a quiet mating reply can be outside the capture
            // search. Deeper completed iterations already cover every reply.
            if let move = preferred[position], depth > 1 || move == choice || survivesReply(move) {
                choice = move
            }
            if abs(value) >= mate - 32 { break }
        }
        if Task.isCancelled { return nil }
        return choice ?? legal.first
    }

    private mutating func survivesReply(_ move: Board.Move) -> Bool {
        guard remaining > 0, !budget.shouldStop else { return false }
        remaining -= 1
        board.make(move)
        defer { board.unmake() }
        if let result = board.result { return result != 1 }
        for reply in board.moves(capturesOnly: false) {
            guard remaining > 0, !budget.shouldStop else { return false }
            remaining -= 1
            board.make(reply)
            let lost = board.result == -1
            board.unmake()
            if lost { return false }
        }
        return true
    }

    private mutating func search(depth: Int, ply: Int, alpha: Int, beta: Int) -> Int? {
        guard remaining > 0 else { return nil }
        remaining -= 1
        if remaining.isMultiple(of: 32) && budget.shouldStop { return nil }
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
