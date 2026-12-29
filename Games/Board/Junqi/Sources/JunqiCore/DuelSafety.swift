extension JunqiBoard {
    /// Two independently mobile units cannot both be captured in one reply.
    /// Moving into an empty camp can block its entrance, so require at least
    /// one other destination before skipping the full immobilization check.
    func secureMobility(_ position: [JunqiPiece?], for seat: Int) -> Bool {
        var units = 0
        var firstTarget: Int?
        var independent = false
        for p in points where position[p]?.owner == seat {
            let targets = self.targets(from: p, for: seat, pieces: position)
            guard let first = targets.first else { continue }
            units += 1
            if firstTarget == nil { firstTarget = first }
            if targets.count > 1 || firstTarget != first || !camps.contains(first) {
                independent = true
            }
            if units >= 2 && independent { return true }
        }
        return false
    }
}

extension JunqiView {
    /// The Open board is fully visible. Hidden calls the same reply check
    /// separately for each possible outcome of the initial exchange.
    func losesInOpen(from: Int, to: Int, battle: JunqiBattle?, for seat: Int) -> Bool {
        guard battle != .flagCaptured, moveCount + 1 < JunqiGame.movesPerSeat * 2 else { return false }
        var position = pieces
        JunqiBattle.apply(battle, from: from, to: to, on: &position)
        return losesOnReply(on: position, for: seat)
    }

    /// A reply may win by taking the flag, trading away the last mobile
    /// piece or simply occupying its only exit. Check before search pruning.
    func losesOnReply(on position: [JunqiPiece?], for seat: Int, army: HiddenArmy? = nil) -> Bool {
        let geometry = board
        let enemy = 1 - seat
        let flag = position.firstIndex(of: JunqiPiece(owner: seat, rank: .flag))
        let secure = geometry.secureMobility(position, for: seat)
        var threats = [(point: Int, ranks: Set<JunqiRank>)]()
        for from in geometry.points where position[from]?.owner == enemy {
            if secure, let flag, !geometry.mayReach(from: from, to: flag) { continue }
            let ranks = army?.options[from] ?? position[from]?.rank.map { [$0] } ?? []
            var winning = Set<JunqiRank>()
            for rank in Set(ranks) where rank.mobile {
                var reply = position
                reply[from] = JunqiPiece(owner: enemy, rank: rank)
                let targets = geometry.targets(from: from, for: enemy, pieces: reply)
                for to in targets {
                    if to == flag {
                        winning.insert(rank)
                        break
                    }
                    if secure { continue }
                    let battle = position[to]?.rank.map { JunqiBattle.resolve(rank, against: $0) }
                    var after = reply
                    JunqiBattle.apply(battle, from: from, to: to, on: &after)
                    if !canPlay(seat, on: after) {
                        winning.insert(rank)
                        break
                    }
                }
            }
            if winning.isEmpty { continue }
            if ranks.allSatisfy(winning.contains) { return true }
            threats.append((from, winning))
        }
        // Each individual rank is already supported. Only joint threats
        // need a new matching, e.g. two points sharing one last engineer.
        guard threats.count > 1, let army else { return false }
        return !army.canAvoid(threats)
    }
}
