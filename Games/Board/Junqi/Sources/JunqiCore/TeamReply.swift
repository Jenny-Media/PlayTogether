/// Rank replies in a sampled team rotation. The relationship to
/// the root player selects a model independently of deal and opponent.
enum TeamReply {
    case opponent, partner

    // Logit weights rounded to hundredths. Fitted to local Junqi replays.
    // Feature order and scaling are shared with the offline fitter.
    typealias Features = SIMD32<Int32>
    var weights: Features {
        switch self {
        case .opponent:
            return [90, 138, 110, -20, -341, -1, 249, 165, 52, 53, 8, 308, 333, 27, 0, -175,
                    -33, -128, -166, 80, 211, -314, 313, 151, -110, 0, 166, -97, 39, 99, 0, 29]
        case .partner:
            return [265, 270, -65, 52, -350, 34, 277, 52, 145, -71, 144, -5, 189, -82, -1, -272,
                    -39, -3, -142, -16, 69, -117, 181, 278, -37, 0, 394, -24, 127, 1, 0, -12]
        }
    }

    /// Common denominator of the feature scales (9, 81, 6, 4, 36 and 5).
    /// Integer scores give deterministic ties across platforms.
    static let scale: Int32 = 1_620

    /// A response is based only on the active player's updated observation.
    /// Known flags precede possible flags. In an emergency the original
    /// Expert policy handles all remaining choices.
    /// Return one move per distinct possible flag target in Team Open.
    static func moves(in actor: JunqiView, model: Self?) -> [JunqiMove] {
        guard let position = Position(actor) else { return [] }
        let weights = model?.weights
        var attempts = [(point: Int, move: JunqiMove)]()
        var best: JunqiMove?
        var value = Int32.min
        for p in actor.board.points where actor.pieces[p]?.owner == position.player {
            for t in actor.targets(from: p) {
                let move = JunqiMove.move(from: p, to: t)
                if let owner = actor.pieces[t]?.owner, position.flags[owner].contains(t) {
                    if position.flags[owner].count == 1 { return [move] }
                    // A second attacker on the same headquarters does
                    // not make it a more likely flag location.
                    if !attempts.contains(where: { $0.point == t }) { attempts.append((t, move)) }
                }
                guard let weights, attempts.isEmpty else { continue }
                let x = position.features(from: p, to: t)
                // Each feature has absolute value <= 32 * scale (the
                // history window). The entire dot product fits in Int32.
                let score = (x &* weights).wrappedSum()
                if score > value { value = score; best = move }
            }
        }
        if let first = attempts.first {
            return actor.variant == .teamOpen ? attempts.map(\.move) : [first.move]
        }
        // A sampled reply must stay inside the outer search's budget.
        if model == nil { best = actor.positionalMove(difficulty: .expert) }
        return best.map { [$0] } ?? []
    }

    struct Position {
        private let actor: JunqiView
        let player: Int
        let flags: [[Int]]
        private let goals, homes: [Int]

        init?(_ actor: JunqiView) {
            guard actor.seatCount == 4, !actor.deploying,
                  let player = actor.turn, player == actor.viewer else { return nil }
            self.actor = actor
            self.player = player
            flags = actor.flagCandidates()
            goals = flags[(player + 1) % 4] + flags[(player + 3) % 4]
            homes = flags[player] + flags[(player + 2) % 4]
        }

        /// Called only for legal targets of the actor's own mobile pieces.
        func features(from p: Int, to t: Int) -> Features {
            guard let rank = actor.pieces[p]?.rank else { return .zero }
            let before = actor.board.distance(p, toAny: goals)
            let after = actor.board.distance(t, toAny: goals)
            let strength = Int32(rank.strength)
            let power = strength * (scale / 9)
            let advance = Int32(before - after)
            var x = Features.zero
            // Rank, approach to the opposing flags, camps and repeated moves.
            x[0] = power
            x[1] = strength * strength * (scale / 81)
            x[2] = rank == .engineer ? scale : 0
            x[3] = rank == .bomb ? scale : 0
            x[4] = Int32(after) * (scale / 6)
            x[5] = advance * (scale / 4)
            x[6] = after == 1 ? scale : 0
            x[7] = after == 2 ? scale : 0
            x[8] = advance > 0 ? power : 0
            x[9] = advance > 0 ? scale : 0
            x[10] = advance * strength * (scale / 36)
            x[11] = rank == .engineer ? x[5] : 0
            x[12] = actor.board.camps.contains(t) ? scale : 0
            x[13] = actor.board.camps.contains(p) ? scale : 0
            x[14] = actor.board.headquarters.contains(t) ? scale : 0
            x[15] = actor.reversedRecentMove(from: p, to: t) ? scale : 0
            x[16] = Int32(actor.repeatedRoute(from: p, to: t)) * scale
            x[17] = x[12] == 0 ? 0 : power
            // Additional terms for attacks and distance to either home flag.
            if actor.pieces[t] != nil {
                let home = actor.board.distance(t, toAny: homes)
                x[18] = scale
                x[19] = x[0]
                x[20] = x[1]
                x[21] = x[2]
                x[22] = x[3]
                x[23] = x[4]
                x[24] = x[5]
                x[25] = home == 1 ? scale : 0
                x[26] = Int32(max(0, 6 - home)) * (scale / 5)
                x[27] = after <= 3 ? scale : 0
                x[28] = after <= 3 ? x[2] : 0
                x[29] = x[6]
                x[30] = goals.contains(t) ? scale : 0
                x[31] = x[8]
            }
            return x
        }
    }
}
