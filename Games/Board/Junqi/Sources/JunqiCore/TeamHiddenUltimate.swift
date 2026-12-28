import BoardKit

/// Opt-in search for Team Hidden. Only a player projection crosses this
/// boundary. All moves in the line go through the shared rules simulator.
struct TeamHiddenUltimate {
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
        guard view.variant == .teamHidden, !view.deploying,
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
        // Alternate both still possible partner flags. With very few
        // samples, drawing only one can make every move appear to lose.
        let flags = locations[(seat + 2) % 4].shuffled(using: &rng)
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
                        guard let reply = Self.respond(in: line.view(for: actor), urgent: urgent) else {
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

    /// Take known flags first. In a tactical emergency use the original
    /// Expert defense after testing possible flag captures. Otherwise
    /// estimate a fast response to pressure on either teammate.
    private static func respond(in actor: JunqiView, urgent: Bool) -> JunqiMove? {
        guard let player = actor.turn else { return nil }
        let board = actor.board
        let flags = actor.flagCandidates()
        let goals = flags[(player + 1) % 4] + flags[(player + 3) % 4]
        let homes = flags[player] + flags[(player + 2) % 4]
        var attempt, best: JunqiMove?
        var value = Int.min
        for p in board.points where actor.pieces[p]?.owner == player {
            guard let rank = actor.pieces[p]?.rank, rank.mobile else { continue }
            let before = board.distance(p, toAny: goals)
            for t in actor.targets(from: p) {
                let move = JunqiMove.move(from: p, to: t)
                if let owner = actor.pieces[t]?.owner, flags[owner].contains(t) {
                    if flags[owner].count == 1 { return move }
                    if attempt == nil { attempt = move }
                }
                if urgent || attempt != nil { continue }
                let after = board.distance(t, toAny: goals)
                let advance = before - after
                var score = -25 * after + (advance > 0 ? rank.strength * 12 : 0)
                if rank == .engineer { score += 60 * advance }
                if board.camps.contains(t) { score += 80 }
                if after == 1 { score += 1_200 }
                if actor.pieces[t] != nil {
                    let danger = board.distance(t, toAny: homes)
                    score += (rank == .bomb ? 310 : 52 * rank.strength) - 150
                    score += danger == 1 ? 4_500 : max(0, 5 - danger) * 120
                }
                if score > value { value = score; best = move }
            }
        }
        return attempt ?? (urgent ? actor.computerMove(difficulty: .expert) : best)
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
