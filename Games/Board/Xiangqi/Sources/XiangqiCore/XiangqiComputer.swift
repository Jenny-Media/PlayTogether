import BoardKit

extension XiangqiGame {
    public func computerMove(difficulty: BoardDifficulty = .medium) -> XiangqiMove? {
        guard turn != nil, !Task.isCancelled else { return nil }
        return computerMove(difficulty: difficulty, network: difficulty == .easy ? nil : XiangqiNetwork.shared)
    }

    // Keep the original non-neural ladder available if the resource is missing.
    func computerMove(difficulty: BoardDifficulty, network: XiangqiNetwork?) -> XiangqiMove? {
        switch difficulty {
        case .easy: break
        case .medium:
            if let network { return tacticalMove(nodes: 1_900, network: network) }
        case .hard: return tacticalMove(nodes: network == nil ? 1_100 : 4_500, network: network)
        case .expert: return tacticalMove(nodes: network == nil ? 5_500 : Self.expertNodes, network: network)
        case .ultimate: return ultimateMove(network: network)
        }

        guard let side = turn else { return nil }
        var best: XiangqiMove?
        var bestScore = Int.min
        for move in legalMoves {
            var next = self
            guard next.play(move, by: side) else { continue }
            if next.winner == side { return move }
            let score: Int
            if next.winner != nil {
                score = -100_000
            } else if next.outcome == .draw {
                score = 0
            } else {
                let capture = piece(at: move.to)?.kind.value ?? 0
                let advance = side.forward * (move.to.row - move.from.row)
                let centrality = abs(move.from.column - 4) - abs(move.to.column - 4)
                let development = piece(at: move.from)?.kind == .general ? -10 : min(advance, 2) + centrality
                let value = capture + development + (next.inCheck ? 15 : 0)
                let reply: Int
                if difficulty == .easy {
                    // Beginners notice a hanging mover, but can miss threats elsewhere.
                    reply = next.legalMoves.contains { $0.to == move.to }
                        ? (piece(at: move.from)?.kind.value ?? 0) / 2 : 0
                } else {
                    reply = next.exchangeRisk()
                }
                score = value - reply
            }
            if score > bestScore {
                bestScore = score
                best = move
            }
        }
        return best
    }

    // The Medium fallback looks for mate and subtracts only the material that a legal
    // recapture cannot recover. Use the played history for adjudication.
    private func exchangeRisk() -> Int {
        var risk = 0
        var line = self
        for reply in legalMoves {
            guard line.play(reply, by: current.side) else { continue }
            defer { _ = line.undo() }
            if line.winner == current.side { return 90_000 }
            guard line.turn != nil, let victim = piece(at: reply.to), victim.kind.value > risk else { continue }
            let attacker = piece(at: reply.from)?.kind.value ?? 0
            let gain = line.legalMoves.contains { $0.to == reply.to } ? attacker : 0
            risk = max(risk, victim.kind.value - gain)
        }
        return risk
    }
}

private extension XiangqiKind {
    var value: Int {
        switch self {
        case .general: 10_000
        case .chariot: 900
        case .cannon: 450
        case .horse: 400
        case .elephant, .advisor: 200
        case .soldier: 100
        }
    }
}

extension XiangqiGame {
    static let expertNodes = 18_000
    static let ultimateNodes = 200_000
    private static let classicalUltimateNodes = 40_000

    /// Benchmarks require the verified model. The app can keep playing with
    /// the previous Ultimate evaluator if its resources are damaged.
    public static var hasNeuralEvaluator: Bool { XiangqiNetwork.shared != nil }

    #if os(macOS)
    @_spi(Benchmark)
    public func benchmarkClassicalUltimateMove() -> XiangqiMove? {
        tacticalMove(nodes: Self.classicalUltimateNodes)
    }
    #endif

    static func ultimateTimeLimit(for budget: PracticeBudget) -> Duration {
        .milliseconds(budget.limit(2_800))
    }

    func ultimateMove(network: XiangqiNetwork?, budget: PracticeBudget = PracticeBudget(),
                      start: ContinuousClock.Instant = .now) -> XiangqiMove? {
        let nodes = network == nil ? Self.classicalUltimateNodes : Self.ultimateNodes
        let deadline = start.advanced(by: Self.ultimateTimeLimit(for: budget))
        return tacticalMove(nodes: nodes, budget: budget, network: network, deadline: deadline)
    }

    func tacticalMove(
        nodes: Int, budget: PracticeBudget = PracticeBudget(), network: XiangqiNetwork? = nil,
        deadline: ContinuousClock.Instant? = nil
    ) -> XiangqiMove? {
        let board = XiangqiAnalysis(game: self, network: network)
        var search = TacticalSearch(board, nodes: nodes, budget: budget, deadline: deadline)
        return search.choose()
    }
}

private struct XiangqiAnalysis: TacticalBoard {
    var game: XiangqiGame
    let network: XiangqiNetwork?
    var position: XiangqiPosition { game.current }
    var inCheck: Bool { game.inCheck }
    var result: Int? {
        if game.turn != nil { return nil }
        guard let winner = game.winner else { return 0 }
        return winner == position.side ? 1 : -1
    }

    func moves(capturesOnly: Bool) -> [XiangqiMove] {
        position.moves(capturesOnly: capturesOnly)
    }

    mutating func make(_ move: XiangqiMove) { _ = game.play(move, by: position.side) }
    mutating func unmake() { _ = game.undo() }

    func priority(_ move: XiangqiMove) -> Int {
        guard let target = game.piece(at: move.to) else { return 0 }
        return 16 * target.kind.value - min(900, game.piece(at: move.from)?.kind.value ?? 0)
    }

    var evaluation: Int {
        let board = position
        if let network { return network.evaluate(board.cells, board.side) }
        var total = 0
        for i in board.cells.indices {
            guard let piece = board.cells[i] else { continue }
            let file = 4 - abs(i % 9 - 4)
            let rank = piece.side == .red ? 9 - i / 9 : i / 9
            var value = piece.kind.value
            switch piece.kind {
            case .soldier:
                value += rank >= 5 ? 55 + 10 * file + (rank == 9 ? -60 : 4 * rank) : 4 * rank
            case .horse:
                value += 8 * file + 9 * min(rank, 9 - rank) - (rank == 0 ? 22 : 0)
            case .chariot:
                value += 4 * file + (rank > 0 ? 20 : 0) + (rank == 8 ? 20 : 0)
            case .cannon:
                value += 4 * file + (file == 4 ? 15 : 0)
            case .general:
                value += 12 * file - 25 * rank
            case .elephant, .advisor:
                value += 3 * file
            }
            total += board.side == piece.side ? value : -value
        }
        return total
    }
}
