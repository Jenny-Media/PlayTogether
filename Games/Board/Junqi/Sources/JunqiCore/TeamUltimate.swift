import BoardKit

/// Opt-in search for both team variants. Only a player projection crosses this
/// boundary. All moves in the line go through the shared rules simulator.
struct TeamUltimate {
    /// Short samples can miss a decisive hidden exchange. Target at
    /// least 16, while always respecting the actual thermal deadline.
    static func dealLimit(_ budget: PracticeBudget) -> Int {
        max(16, budget.limit(32))
    }

    /// Allow the final step, unwinding and the caller's projection time
    /// to fit inside the outer deadline, even after a scheduling delay.
    static func refinementTime(_ budget: PracticeBudget) -> Duration {
        .milliseconds(budget.limit(7_000))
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
        let cutoff = ContinuousClock.now.advanced(by: Self.refinementTime(budget))
        func stopped() -> Bool { budget.shouldStop || ContinuousClock.now >= cutoff }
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
        guard let model = HiddenInformation(view: view) else { return decision() }
        let moves = view.board.points.flatMap { p in
            view.targets(from: p).map { JunqiMove.move(from: p, to: $0) }
        }
        guard let preferred = moves.firstIndex(of: fallback) else { return nil }
        let urgent = TeamRoutes.needsDefense(view)
        // A shuffled prefix can make two interceptions look equally
        // reliable. Start with the one covering the most supported ranks
        // and wait until the comparison includes each distinguishing rank.
        var defense = urgent ? interception(moves, flags: locations, model: model, preferred: fallback) : nil
        if let defense {
            best = defense.move
        } else if urgent, case let .move(from, _) = fallback,
                  moves.allSatisfy({ move in
                      if case let .move(p, _) = move { return p == from }
                      return false
                  }), let camp = view.targets(from: from).first(where: view.board.camps.contains) {
            // Only one piece can move. An occupied camp cannot be
            // attacked. Keep it sheltered until a comparison finishes.
            best = .move(from: from, to: camp)
        }
        guard maxTransitions > 0, !stopped() else { return decision() }
        let plan = urgent ? nil : TeamRoutes(view: view, seat: seat, flags: locations)
        let priorities = moves.map { plan?.priority($0) ?? 0 }
        var scores = Array(repeating: 0, count: moves.count)
        // Each complete deal must account for all the flag targets a
        // responding player could try, even if time runs out immediately
        // afterwards. Average at each fork so a later choice cannot give
        // an earlier branch extra weight. Each line ends within one round.
        func rollout(_ world: JunqiSimulator, move: JunqiMove, ply: Int, priority: Int) -> Int? {
            var line = world
            var action = move
            for step in ply..<4 {
                guard work < maxTransitions, !stopped(), let actor = line.turn,
                      line.play(action, by: actor) else { return nil }
                work += 1
                if line.result != nil { return value(of: line, urgent: urgent) }
                if step == 3 { return value(of: line, urgent: urgent) + priority }
                guard work < maxTransitions, !stopped(), let next = line.turn else { return nil }
                let response: TeamReply = step == 1 ? .partner : .opponent
                let replies = TeamReply.moves(in: line.view(for: next), model: urgent ? nil : response)
                guard let first = replies.first else { return nil }
                if replies.count == 1 {
                    action = first
                    continue
                }
                var sum = 0
                for reply in replies {
                    guard let score = rollout(line, move: reply, ply: step + 1, priority: priority) else {
                        return nil
                    }
                    sum += score
                }
                return sum / replies.count
            }
            return nil
        }

        // A visible partner is fixed by deployment evidence. In Team Hidden
        // compare the two possible partner flags in complete sample pairs
        // until the history determines which one is real.
        let flags = view.variant == .teamHidden
            ? locations[(seat + 2) % 4].shuffled(using: &rng) : []
        let probes = contestedPoint(moves, flag: locations[seat].first).map {
            model.defenderHypotheses(at: $0).shuffled(using: &rng)
        } ?? []
        let limit = Self.dealLimit(budget)
        for index in 0..<limit {
            let flag = flags.count == 2 ? flags[index % 2] : nil
            guard work < maxTransitions, !stopped() else { break }
            // Try each defender rank once. Some locally supported ranks
            // have no legal completion. Spend that draw on a normal world.
            var sample: JunqiSimulator?
            if index < probes.count {
                sample = probes[index].sample(using: &rng, budget: budget, partnerFlagAt: flag)
            }
            guard !stopped(),
                  let world = sample ?? model.sample(using: &rng, budget: budget, partnerFlagAt: flag) else {
                break
            }
            for i in moves.indices {
                guard let score = rollout(world, move: moves[i], ply: 0, priority: priorities[i]) else {
                    return decision()
                }
                scores[i] += score
            }
            guard !stopped() else { break }
            if let guardMove = defense, !guardMove.pending.isEmpty,
               let rank = world.view(for: guardMove.owner).pieces[guardMove.target]?.rank {
                defense?.pending.remove(rank)
            }
            // Neither half of an unresolved pair gets a vote on its own.
            if flags.count == 2 && index.isMultiple(of: 2) { continue }
            completed = index + 1
            // A locally supported rank need not have a legal completion.
            // A full search still decides between all moves on its merits.
            if completed < limit, let defense, !defense.pending.isEmpty { continue }
            var leader = preferred
            for i in moves.indices where scores[i] > scores[leader] { leader = i }
            best = moves[leader]
        }
        return decision()
    }

    private struct Interception {
        let move: JunqiMove
        let owner, target: Int
        var pending: Set<JunqiRank>
    }

    /// Against a single direct flag threat, compare legal captures using
    /// the player's observation before making any draws. Headquarters have
    /// only direct roads. An exchange removes the intruder as well.
    private func interception(_ moves: [JunqiMove], flags: [[Int]], model: HiddenInformation,
                              preferred: JunqiMove) -> Interception? {
        let board = view.board
        let homes = [seat, (seat + 2) % 4].flatMap { flags[$0].count == 1 ? flags[$0] : [] }
        var threat: (point: Int, owner: Int, ranks: Set<JunqiRank>)?
        for p in board.points {
            guard let owner = view.pieces[p]?.owner, owner % 2 != seat % 2,
                  view.moveCount + (owner - seat + 4) % 4 < 4 * JunqiSimulator.movesPerSeat,
                  board.exits(from: p, for: owner, pieces: view.pieces).contains(where: homes.contains) else {
                continue
            }
            let ranks = model.attackers(at: p)
            guard !ranks.isEmpty else { continue }
            guard threat == nil else { return nil }
            threat = (p, owner, ranks)
        }
        guard let threat else { return nil }
        var best: JunqiMove?
        var widest = Set<JunqiRank>()
        var common = threat.ranks
        for move in moves {
            guard case let .move(from, to) = move, to == threat.point,
                  let rank = view.pieces[from]?.rank else { continue }
            let stopped = threat.ranks.filter { JunqiBattle.resolve(rank, against: $0) != .defenderWins }
            common.formIntersection(stopped)
            if stopped.count > widest.count || (stopped.count == widest.count && move == preferred) {
                best = move
                widest = stopped
            }
        }
        guard let best, !widest.isEmpty else { return nil }
        return Interception(move: best, owner: threat.owner, target: threat.point, pending: widest.subtracting(common))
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
