import BoardKit

/// A line through an empty intersection has eight relevant neighbors.
/// Encode them as base-3 digits (empty, friendly, blocked). Treat edges as
/// blockers. A placement changes only the lines that contain that point.
struct GomokuSearch {
    private static let size = GomokuGame.size
    private static let count = size * size
    private static let mate = 1_000_000
    private static let five = 1 << 24, four = 1 << 18, three = 1 << 12
    private static let patterns: [Int] = (0..<6561).map { code in
        var stones = 1 << 4, blocked = 0, digits = code
        for i in 0...8 where i != 4 {
            if digits % 3 == 1 { stones |= 1 << i }
            if digits % 3 == 2 { blocked |= 1 << i }
            digits /= 3
        }
        var wins = 0, pairs = [Int](), value = 0
        for start in 0...4 {
            let window = 31 << start
            if window & blocked != 0 { continue }
            let gaps = window & ~stones
            switch gaps.nonzeroBitCount {
            case 0: return five
            case 1: wins |= gaps
            case 2:
                // Overlapping windows can require the exact same two stones.
                if !pairs.contains(gaps) { pairs.append(gaps) }
            case 3: value += 2
            default: break
            }
        }
        // Two distinct windows needing a shared point and different other
        // points turn into an unanswerable four by playing the shared point.
        if wins != 0 { return four * wins.nonzeroBitCount }
        var seen = 0
        for pair in pairs {
            if seen & pair != 0 { return three }
            seen |= pair
        }
        return pairs.count * 20 + value
    }

    private struct Update {
        let slot, factor: Int
    }

    private static let geometry: (edges: [Int], changes: [[Update]]) = {
        var edges = [Int](repeating: 0, count: count * 4)
        var changes = [[Update]](repeating: [], count: count)
        for i in 0..<count {
            let point = GomokuPoint(row: i / size, column: i % size)
            for (direction, axis) in GomokuGame.axes.enumerated() {
                let slot = i * 4 + direction
                var factor = 1
                for step in -4...4 where step != 0 {
                    if let neighbor = point.offset(axis, by: step).index {
                        changes[neighbor].append(Update(slot: slot, factor: factor))
                    } else {
                        edges[slot] += 2 * factor
                    }
                    factor *= 3
                }
            }
        }
        return (edges, changes)
    }()

    private var black = geometry.edges, white = geometry.edges
    private var occupied = [Bool](repeating: false, count: count)
    private var blackScores = [Int](repeating: 0, count: count)
    private var whiteScores = [Int](repeating: 0, count: count)
    private let budget = PracticeBudget()
    private var remaining: Int
    private var root: Int?

    // White has to survive Black's initiative. Reuse the results of
    // transposed replies so we can follow threats past the normal horizon.
    private let defending: Bool
    private struct Entry {
        let depth, value, move: Int
        enum Bound { case lower, upper, exact }
        let bound: Bound
    }
    // One table per move. Placement count fixes turn and ply within the
    // search, so the stone layout alone determines both and the mate score.
    private var table = [UInt64: Entry]()
    private var key: UInt64 = 0
    // Stable Zobrist keys, one for each intersection and color.
    private static let keys = (0..<(2 * count)).map { i -> UInt64 in
        var value = UInt64(i + 1) &* 0x9e3779b97f4a7c15
        value = (value ^ (value >> 30)) &* 0xbf58476d1ce4e5b9
        value = (value ^ (value >> 27)) &* 0x94d049bb133111eb
        return value ^ (value >> 31)
    }

    init(_ game: GomokuGame, nodeLimit: Int = .max) {
        defending = game.turn == .white
        remaining = min(nodeLimit, budget.limit(defending ? 240_000 : 90_000))
        for (ply, point) in game.moves.enumerated() {
            update(point.index!, ply.isMultiple(of: 2), 1)
        }
    }

    private static func score(_ codes: [Int], _ start: Int) -> Int {
        let sum = patterns[codes[start]] + patterns[codes[start + 1]]
            + patterns[codes[start + 2]] + patterns[codes[start + 3]]
        if sum >= five { return mate }
        if sum >= 2 * four { return 100_000 }
        if sum >= four + three { return 24_000 }
        if sum >= 2 * three && sum < four { return 12_000 }
        if sum >= four { return 1000 + (sum % three) }
        if sum >= three { return 700 + (sum % three) }
        return sum
    }

    private mutating func update(_ index: Int, _ first: Bool, _ delta: Int) {
        occupied[index] = delta == 1
        if defending { key ^= Self.keys[index * 2 + (first ? 0 : 1)] }
        for change in Self.geometry.changes[index] {
            let slot = change.slot, i = slot / 4
            black[slot] += (first ? 1 : 2) * delta * change.factor
            white[slot] += (first ? 2 : 1) * delta * change.factor
            if !occupied[i] {
                blackScores[i] = Self.score(black, i * 4)
                whiteScores[i] = Self.score(white, i * 4)
            }
        }
    }

    mutating func choose(for stone: GomokuStone) -> GomokuPoint? {
        for depth in 1...(defending ? 14 : 10) {
            guard let value = search(stone == .black, depth, 0, -Self.mate, Self.mate) else { break }
            if abs(value) > Self.mate / 2 { break }
        }
        guard !Task.isCancelled, let i = root ?? occupied.firstIndex(of: false) else { return nil }
        return GomokuPoint(row: i / Self.size, column: i % Self.size)
    }

    /// A four leaves exactly one legal defense unless we win immediately.
    /// Extend such lines through the search horizon, including counter-fours.
    private mutating func search(_ first: Bool, _ depth: Int, _ ply: Int, _ alpha: Int, _ beta: Int) -> Int? {
        guard remaining > 0 else { return nil }
        remaining -= 1
        if remaining.isMultiple(of: 64) && budget.shouldStop { return nil }
        let cached = defending ? table[key] : nil
        if let cached, cached.depth >= depth {
            switch cached.bound {
            case .exact: return cached.value
            case .lower where cached.value >= beta: return cached.value
            case .upper where cached.value <= alpha: return cached.value
            default: break
            }
        }
        var block: Int?, fork: Int?, blocks = 0
        var offense = 0, defense = 0, potential = 0
        var moves = [(index: Int, priority: Int)]()
        for i in occupied.indices where !occupied[i] {
            let a = first ? blackScores[i] : whiteScores[i]
            let b = first ? whiteScores[i] : blackScores[i]
            if a == Self.mate {
                if ply == 0 { root = i }
                return Self.mate - ply
            }
            if b == Self.mate { block = i; blocks += 1 }
            if a == 100_000 { fork = i }
            offense = max(offense, a)
            defense = max(defense, b)
            potential += min(a, 700) - min(b, 700)
            // Beyond the ordinary cutoff, examine forcing fours, forks
            // and direct replies to a potential opponent fork.
            let forcing = defending && ply < 16 && (a >= 1000 || b >= 100_000)
            if (depth > 0 || forcing) && (a + b > 0 || ply == 0) {
                let hint = (ply == 0 && root == i) || cached?.move == i ? 10_000_000 : 0
                moves.append((i, hint + 11 * a + 10 * b))
            }
        }
        if blocks > 1 {
            if ply == 0 { root = block }
            return ply + 1 - Self.mate
        }
        var best = alpha
        if let block {
            // A forcing line can exhaust even the first iteration. Preserve
            // the only defense before searching any of its continuations.
            if ply == 0 { root = block }
            moves = [(block, 0)]
        } else if let fork {
            if ply == 0 { root = fork }
            return Self.mate - ply - 2
        } else if moves.isEmpty {
            return potential + 2 * offense - defense
        } else {
            // A four forces a reply. Keep the option of stopping in a quiet
            // position, but never pass when the opponent can fork next turn.
            if depth <= 0 && defense < 100_000 {
                best = max(best, potential + 2 * offense - defense)
                if best >= beta { return best }
            }
            moves.sort { $0.priority > $1.priority }
        }
        if ply >= 22 { return potential }
        var choice = moves[0].index
        // The first iteration may run out of nodes while defending a fork.
        // Keep its best ordered move until a whole iteration succeeds.
        if ply == 0 && root == nil { root = choice }
        let width = ply == 0 ? 16 : (ply < 3 ? 10 : 6)
        for move in moves.prefix(width) {
            update(move.index, first, 1)
            let reply = search(!first, depth - 1, ply + 1, -beta, -best)
            update(move.index, first, -1)
            guard let reply else { return nil }
            if -reply > best { best = -reply; choice = move.index }
            if best >= beta { break }
        }
        if defending && (depth > 0 || block == nil) {
            let bound: Entry.Bound = best >= beta ? .lower : best <= alpha ? .upper : .exact
            table[key] = Entry(depth: depth, value: best, move: choice, bound: bound)
        }
        if ply == 0 { root = choice }
        return best
    }
}
