import BoardKit

/// Two-player Hidden. The simulator gets a complete sampled deal.
/// The only real input to search is the active player's observation.
struct HiddenUltimate {
    struct Decision: Equatable {
        let move: JunqiMove
        let transitions: Int
        let completedDeals: Int
    }

    private let view: JunqiView
    private let board: JunqiBoard
    private let seat, enemy, home: Int
    private let flags: [Int]
    private static let victory = 100_000
    static func dealLimit(_ budget: PracticeBudget) -> Int {
        max(16, budget.limit(24))
    }

    init?(view: JunqiView) {
        guard view.variant == .hidden, let seat = view.turn, view.viewer == seat, !view.deploying,
              let home = view.flagCandidates()[seat].first else { return nil }
        self.view = view
        self.seat = seat
        self.board = view.board
        self.home = home
        enemy = 1 - seat
        flags = view.flagCandidates()[1 - seat]
    }

    private func distanceToHome(_ p: Int) -> Int {
        abs(p / board.columns - home / board.columns) + abs(p % board.columns - home % board.columns)
    }

    private struct Option {
        let move: JunqiMove
        let rank: JunqiRank
        let to, value, cost: Int
    }

    private func candidates() -> [Option] {
        let ordinary = TeamRoutes.costs(view, seat: seat, goals: flags, rank: .division)
        let engineer = TeamRoutes.costs(view, seat: seat, goals: flags, rank: .engineer)
        var options = [Option]()
        for p in board.points where view.pieces[p]?.owner == seat {
            guard let rank = view.pieces[p]?.rank else { continue }
            let before = board.distance(p, toAny: flags)
            for t in view.targets(from: p) {
                let after = board.distance(t, toAny: flags)
                let progress = before - after
                let route = (rank == .engineer ? engineer : ordinary)[t]
                var value = -route - 26 * after + 18 * progress + rank.strength * rank.strength * 6
                if after == 1 { value += 1_800 }
                if after == 2 { value += 270 }
                if after == 3 { value += 95 }
                if board.camps.contains(t) { value += 160 }
                if rank == .engineer { value += 48 * progress }
                if board.headquarters.contains(t) { value -= rank.material }
                if view.pieces[t] != nil && distanceToHome(t) <= 3 { value += 375 }
                var cost = 260 * view.repeatedRoute(from: p, to: t)
                if view.reversedRecentMove(from: p, to: t) { cost += 280 }
                if distanceToHome(p) == 1 { cost += 330 }
                options.append(Option(move: .move(from: p, to: t), rank: rank, to: t, value: value, cost: cost))
            }
        }
        return options
    }

    private func weight(_ activity: [(position: Int, intensity: Int)], _ rival: JunqiView) -> Int {
        var bias = 0
        for (p, count) in activity {
            guard let rank = rival.pieces[p]?.rank else { continue }
            let delta = rank == .engineer ? 1 : rank == .bomb ? -1 : rank.strength - 5
            bias += delta * count
        }
        // Truncated 12 * exp(bias / 10), capped to keep support for rare deals.
        let weights = [6, 7, 8, 8, 9, 10, 12, 13, 14, 16, 17, 19, 21, 24, 26, 29, 32, 36]
        return weights[max(0, min(weights.count - 1, bias + 6))]
    }

    private struct Evaluation {
        var outcome = 0
        var position = 0
    }

    /// Compare moves on the same deals. The spread of *differences*
    /// measures how much the ranking depends on which ranks we drew.
    /// This is a stability heuristic, not a confidence interval. The
    /// probes are stratified and the positional weights are approximate.
    private struct Comparison {
        let count: Int
        var mass = 0
        var totals: [Evaluation]
        var rows = [[Evaluation]]()

        init(count: Int, options: Int) {
            self.count = count
            totals = Array(repeating: Evaluation(), count: options)
        }

        mutating func append(_ row: [Evaluation], likelihood: Int) {
            rows.append(row)
            mass += likelihood
            for i in row.indices {
                totals[i].outcome += row[i].outcome
                totals[i].position += row[i].position
            }
        }

        // Scale to a common denominator. Positional weights must never
        // amplify or discount actual wins and losses.
        private func score(_ value: Evaluation) -> Int {
            value.outcome * HiddenUltimate.victory * mass + value.position * count
        }

        private func leads(_ best: Int, over other: Int, outcomesOnly: Bool) -> Bool {
            func value(_ x: Evaluation) -> Int { outcomesOnly ? x.outcome : score(x) }
            let advantage = Double(value(totals[best]) - value(totals[other]))
            if advantage <= 0 { return false }
            let mean = advantage / Double(count)
            var spread = 0.0
            for row in rows {
                let delta = Double(value(row[best]) - value(row[other])) - mean
                spread += delta * delta
            }
            // Require a lead of more than one paired standard error.
            return mean * mean * Double(count * (count - 1)) > spread
        }

        func decide(incumbent: Int) -> Int {
            var best = 0
            for i in totals.indices where score(totals[i]) > score(totals[best]) { best = i }
            if best == incumbent || leads(best, over: incumbent, outcomesOnly: true) { return best }
            // If the samples do not distinguish a leader, retain the
            // all-ranks tactical choice instead of breaking a noisy tie.
            for i in totals.indices where i != best {
                if !leads(best, over: i, outcomesOnly: false) { return incumbent }
            }
            return best
        }
    }

    func choose<R: RandomNumberGenerator>(using rng: inout R, budget: PracticeBudget = PracticeBudget(),
                                          maxTransitions: Int = .max) -> Decision? {
        // One short, deterministic pass with the existing public rank
        // solver supplies the incumbent even with no simulation budget.
        guard !Task.isCancelled, let duel = HiddenDuel(view: view, seat: seat),
              var choice = duel.choose(budget: PracticeBudget()) else { return nil }
        var work = 0, completed = 0
        func decision() -> Decision? {
            Task.isCancelled ? nil : Decision(move: choice, transitions: work, completedDeals: completed)
        }
        if case let .move(_, t) = choice, flags == [t] { return decision() }
        guard maxTransitions > 0, !budget.shouldStop, let model = HiddenInformation(view: view) else {
            return decision()
        }
        let options = candidates()
        guard let incumbent = options.firstIndex(where: { $0.move == choice }) else { return nil }
        let prior = view.activity(of: enemy)
        let attacker = board.points.first { p in
            view.pieces[p]?.owner == enemy && distanceToHome(p) == 1 && !board.headquarters.contains(p)
        }
        let probes = attacker.map { model.defenderHypotheses(at: $0).shuffled(using: &rng) } ?? []
        let limit = Self.dealLimit(budget)
        var comparison = Comparison(count: limit, options: options.count)
        for sample in 0..<limit {
            guard !budget.shouldStop, work < maxTransitions else { return decision() }
            let probe = sample < probes.count ? probes[sample].sample(using: &rng, budget: budget) : nil
            guard !budget.shouldStop, let world = probe ?? model.sample(using: &rng, budget: budget) else {
                return decision()
            }
            let rival = world.view(for: enemy)
            let likelihood = weight(prior, rival)
            var row = Array(repeating: Evaluation(), count: options.count)
            for (i, move) in options.enumerated() {
                var child = world
                guard !budget.shouldStop, work < maxTransitions, child.play(move.move, by: seat) else { return decision() }
                work += 1
                if let end = child.result {
                    if end == .win(seat) { row[i].outcome = 1 }
                    if end == .win(enemy) { row[i].outcome = -1 }
                    continue
                }
                guard let danger = risk(child, moved: move, work: &work, limit: maxTransitions,
                                        budget: budget) else { return decision() }
                if danger == Self.victory {
                    row[i].outcome = -1
                } else if child.moveCount + 1 < 2 * JunqiSimulator.movesPerSeat {
                    let survivor = child.view(for: seat).pieces[move.to]?.owner
                    let target = rival.pieces[move.to]?.rank
                    var value = survivor == enemy ? 0 : 2 * (target?.material ?? 0)
                    value += survivor == seat ? move.value : -720 - 2 * move.rank.material
                    row[i].position = likelihood * (value - move.cost - danger)
                }
            }
            comparison.append(row, likelihood: likelihood)
        }
        guard !budget.shouldStop else { return decision() }
        let proposal = options[comparison.decide(incumbent: incumbent)].move
        if proposal != choice && duel.allowsReplacement(of: choice, with: proposal) {
            guard !budget.shouldStop else { return decision() }
            choice = proposal
        }
        completed = limit
        return decision()
    }

    /// Worst damage possible in the sampled deal. Each response starts
    /// from the same post-move board. This is a conservative bound,
    /// independent of whether the opponent can identify the best attack.
    private func risk(_ position: JunqiSimulator, moved: Option, work: inout Int,
                      limit: Int, budget: PracticeBudget) -> Int? {
        let rival = position.view(for: enemy)
        let pieces = position.view(for: seat).pieces
        var highest = 0
        for p in board.points where rival.pieces[p]?.owner == enemy {
            guard let rank = rival.pieces[p]?.rank, rank.mobile else { continue }
            for t in rival.targets(from: p) {
                var line = position
                guard work < limit, !budget.shouldStop, line.play(.move(from: p, to: t), by: enemy) else { return nil }
                work += 1
                if line.result == .win(enemy) { return Self.victory }
                let survivor = line.view(for: seat).pieces[t]?.owner
                var danger = 0
                if survivor == enemy {
                    let distance = distanceToHome(t)
                    if distance == 1 { danger += 3_000 }
                    if distance == 2 { danger += 470 }
                    if distance == 3 { danger += 150 }
                }
                if let victim = pieces[t]?.rank, survivor != seat {
                    danger += victim.material * 2 - (survivor == nil ? rank.material : 0)
                    if t == moved.to { danger += max(0, moved.value) + victim.material / 2 }
                }
                highest = max(highest, danger)
            }
        }
        return highest
    }
}
