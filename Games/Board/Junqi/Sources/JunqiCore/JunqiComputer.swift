import BoardKit

extension JunqiView {
    /// Evaluate only the same projection delivered to a human player.
    public func computerMove(difficulty: BoardDifficulty = .medium) -> JunqiMove? {
        guard let seat = viewer, seat == turn else { return nil }
        let geometry = board
        if deploying { return .deploy(geometry.deployment(for: seat)) }

        var goals = geometry.points.filter { point in
            guard let owner = pieces[point]?.owner else { return false }
            return owner % 2 != seat % 2 && pieces[point]?.rank == .flag
        }
        if goals.isEmpty {
            goals = geometry.points.filter { point in
                guard let owner = pieces[point]?.owner else { return false }
                return owner % 2 != seat % 2 && geometry.headquarters.contains(point)
            }
        }
        func distance(_ point: Int) -> Int {
            let w = geometry.columns
            return goals.map { abs($0 / w - point / w) + abs($0 % w - point % w) }.min() ?? 0
        }

        // Only exposed enemy pieces have a known range and strength. Never
        // reconstruct hidden ranks from the host's deployment or deck.
        var threats: [Int: [JunqiRank]] = [:]
        var flagAttackers = Set<Int>()
        if difficulty == .hard {
            for start in geometry.points {
                guard let owner = pieces[start]?.owner, seat % 2 != owner % 2,
                      let rank = pieces[start]?.rank else { continue }
                for target in geometry.targets(from: start, for: owner, pieces: pieces) {
                    threats[target, default: []].append(rank)
                    if pieces[target]?.rank == .flag { flagAttackers.insert(start) }
                }
            }
            // A covered piece next to our flag may be able to take it.
            let ownFlags = geometry.points.filter {
                pieces[$0]?.rank == .flag && pieces[$0]?.owner.map { $0 % 2 == seat % 2 } == true
            }
            for link in geometry.links {
                if ownFlags.contains(link.from) { flagAttackers.insert(link.to) }
                if ownFlags.contains(link.to) { flagAttackers.insert(link.from) }
            }
        }
        var best: JunqiMove?
        var score = Int.min
        if let point = revealPoint(for: seat, difficulty: difficulty, distance: distance) {
            best = .flip(point)
            score = difficulty == .medium ? 20 : 60
        }
        for start in geometry.points where pieces[start]?.owner == seat {
            guard let rank = pieces[start]?.rank else { continue }
            let before = distance(start)
            for target in targets(from: start) {
                let after = distance(target)
                let opponent = pieces[target]
                let progress = before - after
                if difficulty == .easy {
                    // Easy likes nearby captures and advances when no attack is available.
                    let value = opponent?.rank == .flag ? 1000 : opponent == nil ? progress : 70 - abs(progress)
                    if value > score {
                        best = .move(from: start, to: target)
                        score = value
                    }
                    continue
                }

                var value = 3 * progress - after
                let battle = opponent?.rank.map { JunqiBattle.resolve(rank, against: $0) }
                if let enemy = opponent?.rank, let battle {
                    switch battle {
                    case .attackerWins: value += 100 + enemy.strength
                    case .bothRemoved: value += 25 + enemy.strength - rank.strength
                    case .defenderWins: value -= 80
                    case .flagCaptured: value += 1000
                    }
                } else if opponent != nil {
                    value += coveredAttack(rank, headquarters: geometry.headquarters.contains(target),
                                           progress: progress, distance: after, difficulty: difficulty)
                } else if geometry.headquarters.contains(target) {
                    value -= 40
                }
                if difficulty == .hard {
                    if flagAttackers.contains(target), opponent != nil, value > 0 { value += 300 }
                    if after == 1 { value += 80 }
                    if progress > 0 { value += 3 * rank.strength }
                    // Reward safe stops lightly to discourage shuttling between camps.
                    if geometry.camps.contains(target) { value += 5 }
                    if threats[start]?.contains(where: {
                        JunqiBattle.resolve($0, against: rank) == .attackerWins
                    }) == true { value += 42 }
                    if battle == .attackerWins, let enemy = opponent?.rank {
                        value += enemy.strength * 10 - rank.strength * 3
                        if canRecapture(from: start, to: target, rank: rank, seat: seat) {
                            value -= 16 * rank.strength
                        }
                    } else if threats[target]?.contains(where: {
                        JunqiBattle.resolve($0, against: rank) == .attackerWins
                    }) == true { value -= 45 + 12 * rank.strength }
                }
                if reversedRecentMove(from: start, to: target) {
                    value -= difficulty == .hard ? 20 : 10
                }
                if value > score {
                    best = .move(from: start, to: target)
                    score = value
                }
            }
        }
        return best
    }

    /// A flag revealed next to a mobile piece might fall on the very next turn.
    private func revealPoint(for seat: Int, difficulty: BoardDifficulty, distance: (Int) -> Int) -> Int? {
        guard variant == .flip else { return nil }
        let geometry = board
        let options = geometry.points.filter(canFlip)
        guard difficulty != .easy, !options.isEmpty else { return options.first }
        var exposure: [Int: Int] = [:]
        for link in geometry.links {
            for (source, target) in [(link.from, link.to), (link.to, link.from)] {
                guard let piece = pieces[source], let owner = piece.owner,
                      piece.rank?.mobile == true, canFlip(target) else { continue }
                exposure[target, default: 0] += owner == seat ? 1 : 3
            }
        }
        func risk(_ point: Int) -> Int {
            100 * exposure[point, default: 0] + (difficulty == .hard ? distance(point) : 0)
        }
        return options.min { risk($0) < risk($1) }
    }

    /// Headquarters can hold flags. Send engineers and bombs through the
    /// possible mine rows, especially when fighting on two fronts.
    private func coveredAttack(_ rank: JunqiRank, headquarters: Bool, progress: Int,
                               distance: Int, difficulty: BoardDifficulty) -> Int {
        let hard = difficulty == .hard
        var value = 24 + 4 * rank.strength - distance
        if progress > 0 { value += 2 * rank.strength }
        if hard { value += 2 * progress - distance }
        if headquarters { value += hard ? 290 : 90 }
        if rank == .bomb { value += 20 }
        if distance <= 3 {
            if rank == .engineer { value += hard ? 45 : 28 }
            if hard && seatCount == 4 {
                if rank == .engineer { value += 70 }
                else if rank == .bomb { value += 30 }
                else if !headquarters { value -= 25 }
            }
        }
        return value
    }

    /// Recompute attack paths with the origin vacated and the defender removed.
    private func canRecapture(from: Int, to: Int, rank: JunqiRank, seat: Int) -> Bool {
        var after = pieces
        after[from] = nil
        after[to] = pieces[from]
        let geometry = board
        return geometry.points.contains { source in
            guard let piece = after[source], let owner = piece.owner, owner % 2 != seat % 2,
                  let enemy = piece.rank, JunqiBattle.resolve(enemy, against: rank) == .attackerWins else {
                return false
            }
            return geometry.targets(from: source, for: owner, pieces: after).contains(to)
        }
    }
}
