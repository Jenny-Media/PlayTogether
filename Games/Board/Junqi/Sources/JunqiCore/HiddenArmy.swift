/// The 25 deployment slots remain in the constraint system after capture.
/// Each bit represents one physical rank copy in the opposing army.
struct HiddenArmy {
    private static let ranks = JunqiRank.armySet
    static func mask(_ matches: (JunqiRank) -> Bool) -> UInt32 {
        ranks.indices.reduce(0) { matches(ranks[$1]) ? $0 | (1 << $1) : $0 }
    }

    private static let mobile = mask(\.mobile)
    private static let engineer = mask { $0 == .engineer }
    private static let mines = mask { $0 == .mine }
    private static let flag = mask { $0 == .flag }
    static let initial: [UInt32] = (0..<25).map { index in
        mask { rank in
            switch rank {
            case .flag: index == 1 || index == 3
            case .mine: index < 10
            case .bomb: index < 20
            default: true
            }
        }
    }

    private let slots: [Int]
    private let allowed: [UInt32]
    let options: [[JunqiRank]]

    init?(enemy: Int, board: JunqiBoard, opening: [JunqiPiece?], history: [JunqiStep]) {
        var cells = opening
        var identity = Array(repeating: -1, count: cells.count)
        var domains = Self.initial
        for (slot, point) in board.home(for: enemy).enumerated() { identity[point] = slot }
        for step in history {
            guard case let .moved(from, to, battle) = step.event else { return nil }
            let moving = identity[from], defending = identity[to]
            if moving >= 0 {
                domains[moving] &= Self.mobile
                // Only an engineer can take a bent or detouring rail route.
                if domains[moving] & Self.engineer != 0 {
                    cells[from] = JunqiPiece(owner: enemy, rank: .platoon)
                    if !board.targets(from: from, for: enemy, pieces: cells).contains(to) {
                        domains[moving] &= Self.engineer
                    }
                }
            }
            let flag = step.flags.first { cells[$0]?.owner == enemy }
            if let flag, identity[flag] >= 0 { domains[identity[flag]] &= Self.flag }
            if let battle {
                let slot = max(moving, defending)
                guard slot >= 0, let own = cells[moving >= 0 ? to : from]?.rank else { return nil }
                let died = battle == .bothRemoved || battle == (moving >= 0 ? .defenderWins : .attackerWins)
                domains[slot] &= Self.mask { rank in
                    // A commander casualty always discloses its own flag.
                    if died && (rank == .commander) != (flag != nil) { return false }
                    return (moving >= 0 ? JunqiBattle.resolve(rank, against: own)
                        : JunqiBattle.resolve(own, against: rank)) == battle
                }
            }
            JunqiBattle.apply(battle, from: from, to: to, on: &cells)
            if battle != .defenderWins { identity[to] = battle == .bothRemoved ? -1 : moving }
            identity[from] = -1
        }
        guard let feasible = Self.support(domains) else { return nil }
        self.init(slots: identity, allowed: feasible)
    }

    /// A hypothetical exchange can consume the only remaining copy of
    /// a rank. Recompute support before asking which other piece can reply.
    func after(_ outcome: JunqiBattle?, attacking point: Int, with rank: JunqiRank) -> HiddenArmy {
        let slot = slots[point]
        guard let outcome, slot >= 0 else { return self }
        var next = allowed
        next[slot] &= Self.mask { JunqiBattle.resolve(rank, against: $0) == outcome }
        guard next[slot] != allowed[slot], let feasible = Self.support(next) else { return self }
        return HiddenArmy(slots: slots, allowed: feasible)
    }

    init(slots: [Int], allowed: [UInt32]) {
        self.slots = slots
        self.allowed = allowed
        options = Self.ranksByPoint(slots, allowed)
    }

    // Some captured pieces remain ambiguous. They still compete for the
    // three mines, so count original identities rather than live squares.
    private var uncertainMines: (remaining: Int, slots: Int) {
        var remaining = Self.mines.nonzeroBitCount, slots = 0
        for domain in allowed where domain & Self.mines != 0 {
            if domain & ~Self.mines == 0 { remaining -= 1 } else { slots += 1 }
        }
        return (remaining, slots)
    }

    /// Give a mine the share required by the remaining inventory. Conditional
    /// on a non-mine, retain copy frequencies as a heuristic for rank odds.
    func weights(at point: Int) -> (mine: Int, other: Int) {
        let domain = options[point]
        let mines = domain.count { $0 == .mine }
        guard mines > 0, mines < domain.count else { return (1, 1) }
        let (remaining, slots) = uncertainMines
        return (remaining * (domain.count - mines), (slots - remaining) * mines)
    }

    /// Outside HQ, every unit with an exit would have to be a mine for
    /// the game to end now. Test their joint feasibility, including slots
    /// that are already known to hold mines.
    func canBlockade(at exits: [Int]) -> Bool {
        guard exits.count <= Self.mines.nonzeroBitCount else { return false }
        var blocked = allowed
        for p in exits {
            let slot = slots[p]
            blocked[slot] &= Self.mines
            if blocked[slot] == 0 { return false }
        }
        return Self.support(blocked) != nil
    }

    /// Can one complete deployment avoid every winning reply at once?
    /// Removed pieces still consume ranks, even if their identities are uncertain.
    func canAvoid(_ threats: [(point: Int, ranks: Set<JunqiRank>)]) -> Bool {
        var remaining = allowed
        for (point, ranks) in threats {
            let slot = slots[point]
            remaining[slot] &= ~Self.mask(ranks.contains)
        }
        return Self.support(remaining) != nil
    }

    /// For uncertain exits only, estimate odds by drawing without replacement.
    func blockadeValue(at exits: [Int], victory: Int) -> Int {
        guard canBlockade(at: exits) else { return 0 }
        let (remaining, slots) = uncertainMines
        guard remaining >= exits.count, slots >= exits.count else { return 0 }
        var value = victory
        for i in exits.indices { value = value * (remaining - i) / (slots - i) }
        return value
    }

    private static func ranksByPoint(_ identity: [Int], _ feasible: [UInt32]) -> [[JunqiRank]] {
        identity.map { slot in
            guard slot >= 0 else { return [] }
            let domain = feasible[slot]
            return Self.ranks.indices.compactMap { domain & (1 << $0) != 0 ? Self.ranks[$0] : nil }
        }
    }

    /// Find one complete assignment, then keep precisely the edges that occur
    /// in some complete assignment. Switching assignments rotates rank copies
    /// along alternating cycles. No enumeration of full deployments is needed.
    static func support(_ domains: [UInt32]) -> [UInt32]? {
        guard domains.count < UInt32.bitWidth else { return nil }
        var free = (UInt32(1) << domains.count) - 1
        guard domains.allSatisfy({ $0 != 0 && $0 & ~free == 0 }) else { return nil }
        var holder = Array(repeating: -1, count: domains.count)
        func assign(_ slot: Int, _ visited: inout UInt32) -> Bool {
            let available = domains[slot] & free
            if available != 0 {
                let copy = available.trailingZeroBitCount
                free &= ~(1 << copy)
                holder[copy] = slot
                return true
            }
            while domains[slot] & ~visited != 0 {
                let copy = (domains[slot] & ~visited).trailingZeroBitCount
                visited |= 1 << copy
                if assign(holder[copy], &visited) {
                    holder[copy] = slot
                    return true
                }
            }
            return false
        }
        for slot in domains.indices {
            var visited: UInt32 = 0
            guard assign(slot, &visited) else { return nil }
        }
        var reach = holder.map { domains[$0] }
        for k in reach.indices {
            let via = reach[k]
            for i in reach.indices where reach[i] & (1 << k) != 0 { reach[i] |= via }
        }
        var result = domains
        for i in holder.indices {
            var cycle: UInt32 = 0
            for j in reach.indices where reach[j] & (1 << i) != 0 { cycle |= 1 << j }
            result[holder[i]] &= cycle
        }
        return result
    }
}
