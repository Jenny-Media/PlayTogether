/// Check the handoff from the next opponent to our partner using only the
/// acting seat's evidence. A reply can end the game before the partner gets
/// a turn. The usual reply model predicts one action and may miss that reply.
struct TeamHandover {
    let board: JunqiBoard
    let next: Int
    let partner: Int
    let rivals: [Int]
    let allies: [Int]
    let army: HiddenArmy

    /// The partner has not moved in either projection, so its deployment
    /// identities are still at their original points or have been captured.
    private func exits(_ position: [JunqiPiece?]) -> [Int] {
        allies.filter { position[$0]?.owner == partner &&
            !board.exits(from: $0, for: partner, pieces: position).isEmpty }
    }

    /// A draw without replacement estimates how often all uncertain
    /// exits belong to mines. Keep the endpoints for impossible and
    /// certain immobilization. Known mines already count in the inventory.
    private func risk(_ army: HiddenArmy, exits: [Int]) -> Int {
        let uncertain = exits.filter { army.options[$0].contains(where: \.mobile) }
        if uncertain.isEmpty { return TeamDefense.full }
        return min(TeamDefense.full - 1, army.blockadeValue(at: uncertain, victory: TeamDefense.full))
    }

    /// Take the strongest single reply backed by the public ranks. A direct
    /// flag capture is already counted for its particular HQ placement.
    func blockadeRisk(on position: [JunqiPiece?], opponent: HiddenArmy) -> Int {
        // Capturing one origin cannot take another. Entering an empty
        // camp can block multiple units, but a non-camp enemy remains
        // attackable. Two assured movers with independent steps suffice.
        var firstCamp: Int?
        var mover = false
        for p in allies where army.options[p].allSatisfy(\.mobile) {
            let steps = board.exits(from: p, for: partner, pieces: position)
            guard let first = steps.first else { continue }
            let soleCamp = steps.count == 1 && board.camps.contains(first) ? first : nil
            if mover && (soleCamp == nil || soleCamp != firstCamp) { return 0 }
            firstCamp = soleCamp
            mover = true
        }

        // With no assured exit, even a quiet reply could leave the
        // partner stuck. Otherwise inspect only captures and camp entries.
        let alreadyBlocked = !mover && army.canBlockade(at: exits(position))
        var worst = 0
        var probe = position
        for p in rivals where position[p]?.owner == next {
            let options = opponent.options[p]
            guard options.contains(where: \.mobile) else { continue }
            let engineer = options.contains(.engineer)
            probe[p] = JunqiPiece(owner: next, rank: engineer ? .engineer : .platoon)
            let targets = board.targets(from: p, for: next, pieces: probe)
            probe[p] = position[p]
            var straight: [Int]?
            for t in targets {
                let attacksPartner = position[t]?.owner == partner
                guard alreadyBlocked || attacksPartner || board.camps.contains(t) else { continue }
                if engineer && straight == nil {
                    probe[p] = JunqiPiece(owner: next, rank: .platoon)
                    straight = board.targets(from: p, for: next, pieces: probe)
                    probe[p] = position[p]
                }
                let detour = straight?.contains(t) == false
                // An attack on our own unit uses its *new* square. Only
                // an attack on the partner conditions the partner's ranks.
                let defenders = attacksPartner ? army.options[t] : position[t]?.rank.map { [$0] } ?? []
                let movers = options.filter { $0.mobile && (!detour || $0 == .engineer) }
                guard !movers.isEmpty else { continue }
                let total = options.count * max(1, defenders.count)
                var sum = 0
                if defenders.isEmpty {
                    var after = position
                    JunqiBattle.apply(nil, from: p, to: t, on: &after)
                    sum = movers.count * risk(army, exits: exits(after))
                } else {
                    for (rank, copies) in Dictionary(grouping: movers, by: { $0 }) {
                        let outcomes = Dictionary(grouping: defenders) { JunqiBattle.resolve(rank, against: $0) }
                        for (battle, victims) in outcomes where battle != .flagCaptured {
                            if !alreadyBlocked && battle == .defenderWins { continue }
                            var after = position
                            JunqiBattle.apply(battle, from: p, to: t, on: &after)
                            let remaining = exits(after)
                            guard army.canBlockade(at: remaining) else { continue }
                            let conditioned = attacksPartner ? army.after(battle, attacking: t, with: rank) : army
                            sum += copies.count * victims.count * risk(conditioned, exits: remaining)
                        }
                    }
                }
                if sum > 0 { worst = max(worst, max(1, sum / total)) }
                if worst == TeamDefense.full { return worst }
            }
        }
        return worst
    }
}
