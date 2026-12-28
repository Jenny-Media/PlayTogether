import BoardKit

extension JunqiView {
    /// Evaluate hidden deployments from legal public evidence only. Unknown
    /// pieces never acquire a sampled true identity. Weight competing battle
    /// outcomes by the remaining possibilities at the point of contact.
    func coveredMove(for seat: Int, budget: PracticeBudget = PracticeBudget()) -> JunqiMove? {
        let geometry = board, width = geometry.columns
        let options = possibleRanks()
        // Four-arm boards offer two routes to a flag and a teammate to
        // defend. Favor direct threats over incidental exchanges there.
        let team = seatCount == 4
        let rivals = geometry.points.filter { point in
            guard let owner = pieces[point]?.owner else { return false }
            return owner % 2 != seat % 2
        }
        let goals = rivals.filter { options[$0].contains(.flag) }
        let flags = goals.filter { options[$0] == [.flag] }
        let guards = geometry.points.filter { point in
            pieces[point]?.owner.map { $0 % 2 == seat % 2 } == true && options[point] == [.flag]
        }
        func distance(_ p: Int, to points: [Int]) -> Int {
            points.map { abs(p / width - $0 / width) + abs(p % width - $0 % width) }.min() ?? 20
        }

        // An enemy can threaten along straight rails even without being an
        // engineer. Unrevealed ranks in headquarters are immobile.
        var intruders = Set<Int>()
        for p in rivals {
            guard let owner = pieces[p]?.owner, options[p].contains(where: { $0.mobile }) else { continue }
            var hypothesis = pieces
            let engineer = options[p].allSatisfy { $0 == .engineer }
            hypothesis[p] = JunqiPiece(owner: owner, rank: engineer ? .engineer : .platoon)
            if geometry.targets(from: p, for: owner, pieces: hypothesis).contains(where: guards.contains) {
                intruders.insert(p)
            }
        }
        // A mobile rank can be boxed in, or freed by vacating the origin.
        // Check our actual legal moves on the resulting board. The opponent
        // must still have a reply, or we win by immobilizing them first.
        func losesMobility(from: Int, to: Int, occupant: JunqiPiece?) -> Bool {
            var position = pieces
            position[from] = nil
            position[to] = occupant
            if canPlay(seat, on: position) { return false }
            for p in rivals where position[p]?.owner == 1 - seat {
                guard !options[p].isEmpty, options[p].allSatisfy(\.mobile) else { continue }
                let rank: JunqiRank = options[p].allSatisfy { $0 == .engineer } ? .engineer : .platoon
                position[p] = JunqiPiece(owner: 1 - seat, rank: rank)
                if !geometry.targets(from: p, for: 1 - seat, pieces: position).isEmpty { return true }
            }
            return false
        }

        let movers = geometry.points.filter { p in
            pieces[p]?.owner == seat && pieces[p]?.rank?.mobile == true && !geometry.headquarters.contains(p)
        }
        let duelContinues = !team && moveCount + 1 < seatCount * JunqiGame.movesPerSeat
        let flagThreat = duelContinues && intruders.count == 1 ? intruders.first : nil
        var best: JunqiMove?
        var bestDefendsFlag = false
        var forcedLoss: JunqiMove?
        var top = Int.min
        for from in movers {
            guard let rank = pieces[from]?.rank else { continue }
            let before = distance(from, to: goals)
            for to in geometry.targets(from: from, for: seat, pieces: pieces) {
                let action = JunqiMove.move(from: from, to: to)
                // A deadline needs a legal fallback even before the first evaluation.
                if budget.shouldStop { return Task.isCancelled ? nil : (best ?? action) }
                if flags.contains(to) { return action }
                let after = distance(to, to: goals)
                let progress = before - after
                let defenders = options[to]
                var wins = 0, stops = 0, exchange = 0
                for enemy in defenders {
                    switch JunqiBattle.resolve(rank, against: enemy) {
                    case .flagCaptured: exchange += 30_000; stops += 1
                    case .attackerWins: exchange += enemy.material; wins += 1; stops += 1
                    case .bothRemoved: exchange += enemy.material - rank.material; stops += 1
                    case .defenderWins: exchange -= rank.material
                    }
                }
                if duelContinues, !defenders.contains(.flag),
                   (!defenders.isEmpty && wins == 0) || geometry.headquarters.contains(to) {
                    // Reject a move only if every possible battle outcome
                    // strands our army. Headquarters immobilize even a winner.
                    var occupants: [JunqiPiece?] = []
                    if defenders.isEmpty || wins > 0 { occupants.append(pieces[from]) }
                    if stops > wins { occupants.append(nil) }
                    if stops < defenders.count { occupants.append(pieces[to]) }
                    if occupants.allSatisfy({ losesMobility(from: from, to: to, occupant: $0) }) {
                        forcedLoss = action
                        continue
                    }
                }
                let count = max(1, defenders.count)
                let survival = defenders.isEmpty ? 100 : wins * 100 / count
                var value = (team ? 6 : 12) * exchange / count / 10
                if !defenders.isEmpty { value -= team ? 180 : 30 }
                if goals.contains(to) { value += 5_000 }
                if intruders.contains(to) { value += 4_000 * stops / count }
                if distance(to, to: guards) <= 2 && !defenders.isEmpty { value += (team ? 1400 : 800) * stops / count }
                if geometry.headquarters.contains(to) && !goals.contains(to) { value -= rank.material }

                var projected = pieces
                projected[from] = nil
                projected[to] = pieces[from]
                let follow = geometry.targets(from: to, for: seat, pieces: projected)
                let approach = follow.map { distance($0, to: goals) }.min() ?? after
                var advance = team ? 20 * (after - approach) - 30 * after
                    : 5 * progress - 12 * after + 35 * (after - approach)
                if rank == .engineer { advance += (team ? 90 : 140) * progress }
                if geometry.camps.contains(to) { advance += team ? 80 : 140 }
                if approach == 0 { advance += team ? 2000 : 900 }
                if after == 1 { advance += team ? 1800 : 1000 }
                if approach == 1 { advance += 200 }
                if progress > 0 { advance += rank.strength * (team ? 5 : 6) }
                if !geometry.camps.contains(to) && survival > 0 {
                    // Vacating the origin can open a rail even on a quiet
                    // retreat. Only use ranks possible in this player's view.
                    let threats = rivals.filter { enemy in
                        guard enemy != to, let owner = projected[enemy]?.owner,
                              options[enemy].contains(where: { $0.mobile }) else { return false }
                        var hypothesis = projected
                        let engineer = options[enemy].allSatisfy { $0 == .engineer }
                        hypothesis[enemy] = JunqiPiece(owner: owner, rank: engineer ? .engineer : .platoon)
                        return geometry.targets(from: enemy, for: owner, pieces: hypothesis).contains(to)
                    }
                    let risk = threats.map { enemy in
                        let attackers = options[enemy].filter { $0.mobile }
                        let dangerous = attackers.count { JunqiBattle.resolve($0, against: rank) == .attackerWins }
                        return rank.material * dangerous / max(1, attackers.count)
                    }.max() ?? 0
                    // Even a successful attack may lose the mover immediately.
                    // Keep this exposure separate from the future route bonus.
                    value -= risk * (team ? 8 : 7) / 10
                }
                // Only survivors can use the route. In team play a failed
                // attack makes no progress, so retain the original distance
                // cost instead of rewarding the loss of a distant piece.
                let stalled = team ? -30 * before : 0
                value += (advance * survival + stalled * (100 - survival)) / 100
                if reversedRecentMove(from: from, to: to) { value -= team ? 160 : 180 }
                // A certain flag capture returns above. Otherwise prefer
                // stopping a direct attack against every plausible rank.
                let defendsFlag = to == flagThreat && stops == defenders.count
                    && defenders.allSatisfy(\.mobile)
                if defendsFlag != bestDefendsFlag ? defendsFlag : value > top {
                    top = value
                    best = action
                    bestDefendsFlag = defendsFlag
                }
            }
        }
        return Task.isCancelled ? nil : (best ?? forcedLoss)
    }
}
