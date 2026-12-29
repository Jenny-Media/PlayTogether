import BoardKit
import Foundation

extension GoGame {
    /// Version 7 inputs for area scoring with positional superko, no suicide
    /// and 7.5 komi. Use the app's own territory and connected components.
    func networkInputs(for side: GoSide, ladders: GoLadders, history: LadderHistory) -> ([Float], [Float]) {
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
        for ko in superkoPoints(for: side) {
            planes[ko * 22 + 6] = 1
        }
        for (age, move) in moves.reversed().lazy.filter(\.isPlay).prefix(5).enumerated() {
            switch move {
            case .place(let p): planes[p * 22 + 9 + age] = 1
            case .pass: globals[age] = 1
            default: break
            }
        }
        for p in ladders.trapped { planes[p * 22 + 14] = 1 }
        for p in history.previous { planes[p * 22 + 15] = 1 }
        for p in history.earlier { planes[p * 22 + 16] = 1 }
        for p in ladders.attacks { planes[p * 22 + 17] = 1 }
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
    let history: LadderHistory
    var children = [GoNode]()
    var prediction: GoNetwork.Prediction?
    var visits = 0
    var sum: Float = 0

    init(_ game: GoGame, history: LadderHistory, move: GoMove = .pass, prior: Float = 1) {
        self.game = game
        self.history = history
        self.move = move
        self.prior = prior
    }

    func visit(_ network: GoNetwork, budget: PracticeBudget) -> Float {
        let value: Float
        if game.scoring || game.playCount >= 2 * game.stones.count {
            value = game.score.winner == game.turn ? 1 : -1
        } else if visits == 0, let side = game.turn {
            let ladders = GoLadders(game, budget: budget)
            let nextHistory = LadderHistory(adding: ladders, to: history)
            let output = network.predict(game, side: side, ladders: ladders, history: history)
            prediction = output
            let logits = output.policy
            let order = logits.indices.sorted { logits[$0] > logits[$1] }
            var normalizer: Float = 0
            var choices: [(GoGame, GoMove, Float)] = []
            // The network can expect dead groups to be removed during
            // scoring. The app keeps every stone unless players mark it.
            // Don't volunteer to end a losing game with open space left.
            let passIndex = game.stones.count
            let playOn = game.playCount < passIndex &&
                (game.playCount < passIndex / 2 || game.score.winner != side)
            var high: Float?
            for i in order where !playOn || i != passIndex {
                if choices.count >= 8 { break }
                if let high, logits[i] < high - 6 { break }
                let action: GoMove = i == game.stones.count ? .pass : .place(i)
                var next = game
                guard next.play(action, by: side) else { continue }
                let weight = exp(logits[i] - (high ?? logits[i]))
                if high == nil { high = logits[i] }
                normalizer += weight
                choices.append((next, action, weight))
            }
            children = choices.map { GoNode($0.0, history: nextHistory, move: $0.1, prior: $0.2 / normalizer) }
            value = output.value + 0.25 * tanh(output.lead / Float(game.size.rawValue))
        } else {
            let exploration = 1.4 * sqrt(Float(visits))
            let baseline = sum / Float(visits) - 0.15
            func score(_ child: GoNode) -> Float {
                let utility = child.visits == 0 ? baseline : -child.sum / Float(child.visits)
                return utility + exploration * child.prior / Float(1 + child.visits)
            }
            guard let child = children.max(by: { score($0) < score($1) }) else { return 0 }
            value = -child.visit(network, budget: budget)
        }
        sum += value
        visits += 1
        return value
    }
}

extension GoGame {
    // One evaluation, normalized over the same legal shortlist as Ultimate.
    // This prior describes move preference, not the probability of winning.
    func policyMove(minimumPrior: Float, budget: PracticeBudget = PracticeBudget()) -> GoMove? {
        guard !budget.shouldStop, let network = GoNetwork.shared else { return nil }
        let root = GoNode(self, history: LadderHistory(self, budget: budget))
        _ = root.visit(network, budget: budget)
        guard let best = root.children.first, best.prior >= minimumPrior, !budget.shouldStop else { return nil }
        return best.move
    }

    func searchMove(budget: PracticeBudget = PracticeBudget()) -> GoMove? {
        // Match the fallback below when time runs out before the first visit.
        guard !budget.shouldStop else { return Task.isCancelled ? nil : .pass }
        guard let network = GoNetwork.shared else { return computerMove(difficulty: .expert) }
        let root = GoNode(self, history: LadderHistory(self, budget: budget))
        let visits: Int
        switch size {
        case .nine: visits = 64
        case .thirteen: visits = 14
        case .nineteen: visits = 9
        }
        for remaining in (0..<budget.limit(visits)).reversed() {
            if budget.shouldStop { break }
            _ = root.visit(network, budget: budget)
            if root.children.count < 2 { break }
            // No unexplored continuation can change a strict visit lead
            // larger than the number of remaining simulations.
            let counts = root.children.map(\.visits).sorted(by: >)
            if counts[0] > counts[1] + remaining { break }
        }
        let best = root.children.max { ($0.visits, $0.prior) < ($1.visits, $1.prior) }
        if let prediction = root.prediction, let side = turn, !budget.shouldStop,
           let move = cleanup(side: side, prediction: prediction, best: best, network: network, budget: budget) {
            return Task.isCancelled ? nil : move
        }
        return Task.isCancelled ? nil : (best?.move ?? .pass)
    }

    /// A second pass starts scoring. If that loses on the unmarked board,
    /// allow a capture or a safe move to close a trapped group's liberties.
    /// Never remove stones by assumption or start a new invasion here.
    func replyToPass(_ side: GoSide, budget: PracticeBudget = PracticeBudget()) -> GoMove? {
        guard !budget.shouldStop else { return Task.isCancelled ? nil : .pass }
        guard score.winner != side, playCount < stones.count * 2,
              let network = GoNetwork.shared else { return .pass }
        let prediction = network.predict(self, side: side)
        for p in cleanupCandidates(side, prediction) {
            if budget.shouldStop { break }
            var next = self
            guard next.play(.place(p), by: side) else { continue }
            let liberties = next.chain(p, on: next.stones).boundary.filter { next.stones[$0] == nil }
            if liberties.count >= 2 { return .place(p) }
            // A capture can leave the whole joined chain vulnerable to snapback.
            // Check the actual reply so a superko ban still protects a safe capture.
            guard !next.lastCaptures.isEmpty, let liberty = liberties.first else { continue }
            if let reply = next.placement(liberty, by: side.opponent),
               reply.captured.count >= next.lastCaptures.count { continue }
            return .place(p)
        }
        return Task.isCancelled ? nil : .pass
    }

    private func cleanupCandidates(_ side: GoSide, _ prediction: GoNetwork.Prediction) -> [Int] {
        let map = prediction.ownership
        var bonus = [Float](repeating: 0, count: stones.count)
        var seen = Set<Int>()
        for p in stones.indices where stones[p] == side.opponent && !seen.contains(p) {
            let (group, border) = chain(p, on: stones)
            seen.formUnion(group)
            let empty = border.filter { stones[$0] == nil }
            if passed, empty.count == 1, let q = empty.first {
                bonus[q] += 2 * Float(group.count + 1)
                continue
            }
            let trapped = group.sorted().reduce(Float.zero) { $0 + map[$1] } / Float(group.count)
            guard trapped > (passed ? 0.8 : 0.65) else { continue }
            for q in empty where map[q] > (passed ? 0.6 : 0.2) {
                bonus[q] += trapped * (Float(group.count) + 1) / Float(empty.count)
            }
        }
        return stones.indices.filter { bonus[$0] > 0 }.sorted {
            if bonus[$0] == bonus[$1] { return prediction.policy[$0] > prediction.policy[$1] }
            return bonus[$0] > bonus[$1]
        }
    }

    /// Play out a favorable endgame. A dead group still blocks area until
    /// physically removed or explicitly marked in the scoring review.
    private func cleanup(side: GoSide, prediction: GoNetwork.Prediction, best: GoNode?,
                         network: GoNetwork, budget: PracticeBudget) -> GoMove? {
        guard playCount >= stones.count / 5, playCount < stones.count * 2,
              prediction.lead > 0, let best else { return nil }
        let map = prediction.ownership
        let confidence = map.reduce(0) { $0 + abs($1) } / Float(map.count)
        guard confidence > 0.67 else { return nil }
        let current = score
        let lead = (Float(current.black) - Float(current.white)) * (side == .white ? -1 : 1)
        guard lead <= min(5, prediction.lead * 0.2) else { return nil }
        let candidates = cleanupCandidates(side, prediction)
        let estimate = best.prediction.map { -$0.lead } ?? prediction.lead
        // Keep a margin in close games and most of a comfortable lead.
        let threshold = min(estimate - 0.6, max(0.4, estimate * 0.60))
        for q in candidates.prefix(budget.limit(4)) {
            if budget.shouldStop { break }
            if best.move == .place(q) { return nil }
            var next = self
            guard next.play(.place(q), by: side) else { continue }
            let after = network.predict(next, side: side.opponent,
                                        ladders: GoLadders(next, budget: budget), history: best.history)
            if -after.lead >= threshold && -after.value >= min(prediction.value - 0.1, 0.8) {
                return .place(q)
            }
        }
        return nil
    }
}
