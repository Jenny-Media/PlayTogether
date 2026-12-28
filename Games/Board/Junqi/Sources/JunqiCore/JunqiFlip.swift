import BoardKit

/// Evaluate a reveal from the public history only. The opponent gets the
/// first move after the flip, even when we reveal a friendly piece.
struct JunqiFlip {
    let point: Int
    let value: Int
    let knownPiece: JunqiPiece?
    // With two cards left, both assignments can be searched explicitly.
    let pair: (points: [Int], cards: [JunqiPiece])?

    init?(view: JunqiView, board: JunqiBoard, budget: PracticeBudget) {
        guard view.variant == .flip, let seat = view.viewer else { return nil }
        let covered = board.points.filter(view.canFlip)
        guard !covered.isEmpty else { return nil }
        let friend = view.unflippedRanks(for: seat)
        let foe = view.unflippedRanks(for: 1 - seat)
        if covered.count == 2, friend.count + foe.count == 2 {
            let cards = friend.map { JunqiPiece(owner: seat, rank: $0) }
                + foe.map { JunqiPiece(owner: 1 - seat, rank: $0) }
            pair = (covered, cards)
        } else {
            pair = nil
        }
        // Only a single remaining piece has a certain identity. Compute it
        // once from public reveals, including pieces no longer on the board.
        if covered.count == 1, friend.count + foe.count == 1 {
            knownPiece = JunqiPiece(owner: friend.isEmpty ? 1 - seat : seat, rank: friend.first ?? foe.first)
        } else {
            knownPiece = nil
        }
        let count = max(1, friend.count + foe.count)
        let ownFlagHidden = friend.contains(.flag)
        let otherFlagHidden = foe.contains(.flag)
        let engineers = friend.count { $0 == .engineer }
        let regulars = friend.count { $0.mobile && $0 != .engineer }
        let pieces = view.pieces
        var guards = [[JunqiRank]](repeating: [], count: pieces.count)
        var threats = guards
        // Covered squares still stop the train. Assign all of them the
        // opposite color at once to get the possible lines of capture.
        for player in 0...1 {
            var position = pieces
            for p in covered { position[p] = JunqiPiece(owner: 1 - player, rank: .platoon) }
            for p in board.points where pieces[p]?.owner == player {
                guard let rank = pieces[p]?.rank, rank.mobile else { continue }
                for target in board.targets(from: p, for: player, pieces: position) {
                    if player == seat { guards[target].append(rank) }
                    else { threats[target].append(rank) }
                }
            }
        }
        func exchange(_ attacker: JunqiRank, _ victim: JunqiRank) -> Int {
            switch JunqiBattle.resolve(attacker, against: victim) {
            case .flagCaptured: return 24_000
            case .attackerWins: return victim.material
            case .bothRemoved: return max(0, victim.material - attacker.material)
            case .defenderWins: return 0
            }
        }
        var best = Int.min, choice = covered[0]
        for p in covered {
            if budget.shouldStop { break }
            var position = pieces
            func victims(_ owner: Int, _ rank: JunqiRank) -> [JunqiRank] {
                position[p] = JunqiPiece(owner: owner, rank: rank)
                return board.targets(from: p, for: owner, pieces: position).compactMap { pieces[$0]?.rank }
            }
            // Only engineers can turn along a railway. Ordinary units all
            // have the same range, but resolve exchanges differently.
            let direct = victims(1 - seat, .platoon)
            let rail = victims(1 - seat, .engineer)
            var score = 0
            // A newly uncovered friendly unit can threaten a known flag.
            // Headquarters never allow an attacker to leave.
            if !otherFlagHidden {
                if victims(seat, .platoon).contains(.flag) { score += 12_000 * regulars }
                if victims(seat, .engineer).contains(.flag) { score += 12_000 * engineers }
            }
            for rank in friend {
                score -= threats[p].map { exchange($0, rank) }.max() ?? 0
            }
            for rank in foe {
                if rank.mobile {
                    let targets = rank == .engineer ? rail : direct
                    score -= targets.map { exchange(rank, $0) }.max() ?? 0
                }
                let capture = guards[p].map { exchange($0, rank) }.max() ?? 0
                score += rank == .flag ? capture / 2 : capture / 4
            }
            // For a flag, account for an enemy approaching a free adjacent
            // square. A camp is especially dangerous since it grants shelter.
            for link in board.links where link.from == p || link.to == p {
                let next = link.from == p ? link.to : link.from
                guard pieces[next] == nil else { continue }
                if board.camps.contains(next) { score -= 3000 }
                if !threats[next].isEmpty && ownFlagHidden {
                    score -= board.camps.contains(next) ? 9000 : 3000
                }
                if !guards[next].isEmpty && otherFlagHidden { score += 1200 }
            }
            if score > best { best = score; choice = p }
        }
        point = choice
        // Average over the remaining deal. Discount this estimate relative
        // to guaranteed exchanges and never let it override a forced win.
        value = min(900, max(-400, best / count / 2))
    }
}
