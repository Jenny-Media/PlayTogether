import BoardKit
import Foundation

extension GoGame {
    /// Version 7 inputs for area scoring with positional superko, no suicide
    /// and 7.5 komi. Use the app's own territory and connected components.
    /// Ladder and historical ladder planes are left neutral.
    func networkInputs(for side: GoSide) -> ([Float], [Float]) {
        var planes = [Float](repeating: 0, count: stones.count * 22)
        var globals = [Float](repeating: 0, count: 19)
        let territory = score.territory
        var visited = Set<Int>()
        for i in stones.indices {
            planes[i * 22] = 1
            if let owner = stones[i] ?? territory[i] {
                planes[i * 22 + (owner == side ? 18 : 19)] = 1
            }
            guard let color = stones[i], !visited.contains(i) else { continue }
            let (members, boundary) = chain(i, on: stones)
            let liberties = boundary.count { stones[$0] == nil }
            for point in members {
                visited.insert(point)
                planes[point * 22 + (color == side ? 1 : 2)] = 1
                if (1...3).contains(liberties) { planes[point * 22 + liberties + 2] = 1 }
            }
        }
        if lastCaptures.count == 1, let ko = lastCaptures.first, !canPlace(ko) {
            planes[ko * 22 + 6] = 1
        }
        for (age, move) in moves.reversed().prefix(5).enumerated() {
            switch move {
            case .place(let p): planes[p * 22 + 9 + age] = 1
            case .pass: globals[age] = 1
            default: break
            }
        }
        globals[5] = Float(GoScore.komi) / (side == .white ? 20 : -20)
        globals[6] = 1
        globals[7] = 0.5
        globals[14] = passed ? 1 : 0
        // All three boards have an odd number of intersections.
        globals[18] = side == .white ? 0.5 : -0.5
        return (planes, globals)
    }
}

/// Small deterministic policy-guided tree. Only the rules engine may
/// advance a node. Visits never assume that a likely move is legal.
private final class GoNode {
    let game: GoGame
    let move: GoMove
    let prior: Float
    var children = [GoNode]()
    var visits = 0
    var sum: Float = 0

    init(_ game: GoGame, move: GoMove = .pass, prior: Float = 1) {
        self.game = game
        self.move = move
        self.prior = prior
    }

    func visit(_ network: GoNetwork) -> Float {
        let value: Float
        if game.scoring || game.moves.count >= 2 * game.stones.count {
            value = game.score.winner == game.turn ? 1 : -1
        } else if visits == 0, let side = game.turn {
            let output = network.predict(game, side: side)
            let logits = output.policy
            let order = logits.indices.sorted { logits[$0] > logits[$1] }
            var normalizer: Float = 0
            var choices: [(GoGame, GoMove, Float)] = []
            // The network can expect dead groups to be removed during
            // scoring. The app keeps every stone unless players mark it.
            // Don't volunteer to end a losing game with open space left.
            let passIndex = game.stones.count
            let playOn = game.moves.count < passIndex &&
                (game.moves.count < passIndex / 2 || game.score.winner != side)
            let high = logits[order.first { !playOn || $0 != passIndex } ?? passIndex]
            for i in order where !playOn || i != passIndex {
                if choices.count >= 8 || (!choices.isEmpty && logits[i] < high - 6) { break }
                let action: GoMove = i == game.stones.count ? .pass : .place(i)
                var next = game
                guard next.play(action, by: side) else { continue }
                let weight = exp(logits[i] - high)
                normalizer += weight
                choices.append((next, action, weight))
            }
            children = choices.map { GoNode($0.0, move: $0.1, prior: $0.2 / normalizer) }
            value = output.value
        } else {
            let exploration = 1.4 * sqrt(Float(visits))
            let baseline = sum / Float(visits) - 0.15
            func score(_ child: GoNode) -> Float {
                let utility = child.visits == 0 ? baseline : -child.sum / Float(child.visits)
                return utility + exploration * child.prior / Float(1 + child.visits)
            }
            guard let child = children.max(by: { score($0) < score($1) }) else { return 0 }
            value = -child.visit(network)
        }
        sum += value
        visits += 1
        return value
    }
}

extension GoGame {
    func searchMove() -> GoMove? {
        let budget = PracticeBudget()
        guard !budget.shouldStop else { return nil }
        guard let network = GoNetwork.shared else { return computerMove(difficulty: .expert) }
        let root = GoNode(self)
        let visits = size == .nine ? 12 : (size == .thirteen ? 8 : 6)
        for _ in 0..<budget.limit(visits) {
            if budget.shouldStop { break }
            _ = root.visit(network)
            if root.children.count < 2 { break }
        }
        if Task.isCancelled { return nil }
        return root.children.max { ($0.visits, $0.prior) < ($1.visits, $1.prior) }?.move ?? .pass
    }
}
