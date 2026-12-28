import BoardKit

/// Opt-in search for both team variants. Only a player projection crosses this
/// boundary. All moves in the line go through the shared rules simulator.
struct TeamUltimate {
    /// Short samples can miss a decisive hidden exchange. Target at
    /// least 16, while always respecting the actual thermal deadline.
    static func dealLimit(_ budget: PracticeBudget) -> Int {
        max(16, budget.limit(32))
    }

    struct Decision: Equatable {
        let move: JunqiMove
        let completedDeals: Int
        let transitions: Int
    }

    private let view: JunqiView
    private let seat: Int

    init?(view: JunqiView) {
        guard view.variant == .teamHidden || view.variant == .teamOpen, !view.deploying,
              let seat = view.viewer, seat == view.turn else { return nil }
        self.view = view
        self.seat = seat
    }

    /// Use the same sample for every legal root move. Only the sum over
    /// finished rotations for all candidates can replace the incumbent.
    func choose<R: RandomNumberGenerator>(using rng: inout R, budget: PracticeBudget = PracticeBudget(),
                                          maxTransitions: Int = .max) -> Decision? {
        guard !Task.isCancelled, let fallback = view.computerMove(difficulty: .expert) else { return nil }
        var best = fallback
        var completed = 0, work = 0
        func decision() -> Decision? {
            Task.isCancelled ? nil : Decision(move: best, completedDeals: completed, transitions: work)
        }
        // Expert takes an identified flag immediately. Do not spend the
        // budget comparing a known win against speculative wins.
        let locations = view.flagCandidates()
        if case let .move(_, t) = fallback, let owner = view.pieces[t]?.owner,
           locations[owner] == [t] { return decision() }
        guard maxTransitions > 0, !budget.shouldStop, let model = HiddenInformation(view: view) else {
            return decision()
        }
        let moves = view.board.points.flatMap { p in
            view.targets(from: p).map { JunqiMove.move(from: p, to: $0) }
        }
        guard let preferred = moves.firstIndex(of: fallback) else { return nil }
        let urgent = TeamRoutes.needsDefense(view)
        let plan = urgent ? nil : TeamRoutes(view: view, seat: seat, flags: locations)
        let priorities = moves.map { plan?.priority($0) ?? 0 }
        var scores = Array(repeating: 0, count: moves.count)
        // A visible partner is fixed by deployment evidence. In Team Hidden
        // compare the two possible partner flags in complete sample pairs
        // until the history determines which one is real.
        let flags = view.variant == .teamHidden
            ? locations[(seat + 2) % 4].shuffled(using: &rng) : []
        let probes = contestedPoint(moves, flag: locations[seat].first).map {
            model.defenderHypotheses(at: $0).shuffled(using: &rng)
        } ?? []
        for index in 0..<Self.dealLimit(budget) {
            let flag = flags.count == 2 ? flags[index % 2] : nil
            guard work < maxTransitions, !budget.shouldStop else { break }
            // Try each defender rank once. Some locally supported ranks
            // have no legal completion. Spend that draw on a normal world.
            var sample: JunqiSimulator?
            if index < probes.count {
                sample = probes[index].sample(using: &rng, budget: budget, partnerFlagAt: flag)
            }
            guard !budget.shouldStop,
                  let world = sample ?? model.sample(using: &rng, budget: budget, partnerFlagAt: flag) else {
                break
            }
            for i in moves.indices {
                var line = world
                var action = moves[i]
                for ply in 0..<4 {
                    guard work < maxTransitions, !budget.shouldStop, let actor = line.turn else { return decision() }
                    if ply > 0 {
                        // Fresh projection after the preceding move, including
                        // disclosures and any newly blocked routes.
                        let response: TeamReply = ply == 2 ? .partner : .opponent
                        let projected = line.view(for: actor)
                        // A Team Open partner flag is known to us, but
                        // the opponents may have two possible targets.
                        // Vary their guesses independently across samples
                        // without giving them our private flag locations.
                        let guess = view.variant == .teamOpen ? index >> (ply - 1) : 0
                        guard let reply = TeamReply.move(in: projected, model: urgent ? nil : response,
                                                        sample: guess) else {
                            return decision()
                        }
                        action = reply
                    }
                    guard !budget.shouldStop, line.play(action, by: actor) else { return decision() }
                    work += 1
                    if line.result != nil { break }
                }
                scores[i] += value(of: line, urgent: urgent)
                if line.result == nil { scores[i] += priorities[i] }
            }
            guard !budget.shouldStop else { break }
            // Neither half of an unresolved pair gets a vote on its own.
            if flags.count == 2 && index.isMultiple(of: 2) { continue }
            completed = index + 1
            var leader = preferred
            for i in moves.indices where scores[i] > scores[leader] { leader = i }
            best = moves[leader]
        }
        return decision()
    }

    /// When different ranks can attack the same piece, a rare defender
    /// can change which attack works. Stratify one such square per search,
    /// preferring the contest nearest our flag. All moves still face the
    /// exact same worlds, including moves that ignore this square.
    private func contestedPoint(_ moves: [JunqiMove], flag: Int?) -> Int? {
        guard let flag else { return nil }
        var first = [Int: JunqiRank]()
        var closest: Int?
        let width = view.board.columns
        func distance(_ p: Int) -> Int {
            abs(p / width - flag / width) + abs(p % width - flag % width)
        }
        for case let .move(from, to) in moves {
            guard view.pieces[to] != nil, let rank = view.pieces[from]?.rank else { continue }
            if let prior = first[to], prior != rank {
                if distance(to) < (closest.map(distance) ?? .max) { closest = to }
            } else {
                first[to] = rank
            }
        }
        return closest
    }

    /// The payoff counts material in the sampled world only after all
    /// players have acted. No reply policy receives another seat's ranks.
    private func value(of world: JunqiSimulator, urgent: Bool) -> Int {
        switch world.result {
        case .win(let winner): return winner % 2 == seat % 2 ? 100_000 : -100_000
        case .draw: return 0
        case nil: break
        }
        let board = view.board
        var score = 0
        for player in 0..<world.seatCount {
            let projected = world.view(for: player)
            let flags = projected.flagCandidates()
            let goals = flags[(player + 1) % 4] + flags[(player + 3) % 4]
            var value = 0, playable = 0, sheltered = 0
            for p in board.points where projected.pieces[p]?.owner == player {
                guard let rank = projected.pieces[p]?.rank, rank.mobile, !board.headquarters.contains(p) else {
                    continue
                }
                if !board.exits(from: p, for: player, pieces: projected.pieces).isEmpty {
                    playable += 1
                    if board.camps.contains(p) { sheltered += 1 }
                }
                let distance = board.distance(p, toAny: goals)
                value += rank.material + 12 * (20 - distance)
                if board.camps.contains(p) { value += 70 }
                if distance == 1 { value += player == seat ? 2_000 : 900 }
                if !urgent {
                    let power = rank == .engineer ? 6 : rank.strength
                    value += max(0, 7 - distance) * (25 + 10 * power)
                    if distance <= 3 { value += 240 }
                    if distance == 1 { value += player == seat ? 3_000 : 900 }
                }
            }
            // A player with one exposed unit left can lose the entire
            // game to a trade. Count legal exits, including boxed armies.
            if playable == 0 { value -= 6_000 }
            if playable == 1 && sheltered == 0 { value -= 3_000 }
            score += player % 2 == seat % 2 ? value : -value
        }
        return score
    }
}
