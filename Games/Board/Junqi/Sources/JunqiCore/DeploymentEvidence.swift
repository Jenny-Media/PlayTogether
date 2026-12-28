/// The two pieces in a team battle can both be hidden from the viewer.
/// Retain their original deployment identities, including after capture.
/// Propagate compatible ranks across battles and enforce each inventory
/// separately. Cycles between armies can leave extra possibilities.
struct DeploymentEvidence {
    private static let ranks = JunqiRank.armySet
    private static let mobile = HiddenArmy.mask(\.mobile)
    private static let engineer = HiddenArmy.mask { $0 == .engineer }
    private static let commander = HiddenArmy.mask { $0 == .commander }
    private static let flag = HiddenArmy.mask { $0 == .flag }

    private struct Slot {
        let owner: Int
        let index: Int
    }

    private struct Contact {
        let attacker, defender: Slot
        let result: JunqiBattle

        // Each bit denotes a physical rank copy. Precompute compatible
        // defenders so repeated passes need only intersections and unions.
        static let compatible = Dictionary(uniqueKeysWithValues:
            [JunqiBattle.attackerWins, .defenderWins, .bothRemoved, .flagCaptured].map { outcome in
                (outcome, ranks.map { a in HiddenArmy.mask { JunqiBattle.resolve(a, against: $0) == outcome } })
            }
        )

        func constrain(_ masks: inout [[UInt32]]) {
            let a = masks[attacker.owner][attacker.index]
            let b = masks[defender.owner][defender.index]
            guard let table = Self.compatible[result] else { return }
            var possible = a, survivors: UInt32 = 0, targets: UInt32 = 0
            while possible != 0 {
                let i = possible.trailingZeroBitCount
                possible &= possible - 1
                if table[i] & b != 0 {
                    survivors |= 1 << i
                    targets |= table[i]
                }
            }
            masks[attacker.owner][attacker.index] = survivors
            masks[defender.owner][defender.index] &= targets
        }
    }

    private let slots: [Slot?]
    private var domains: [[UInt32]]
    private let contacts: [Contact]

    init?(seats: Int, board: JunqiBoard, opening: [JunqiPiece?], history: [JunqiStep]) {
        var cells = opening
        var slots = [Slot?](repeating: nil, count: cells.count)
        var masks = Array(repeating: HiddenArmy.initial, count: seats)
        for owner in masks.indices {
            for (i, p) in board.home(for: owner).enumerated() {
                slots[p] = Slot(owner: owner, index: i)
                if let rank = opening[p]?.rank { masks[owner][i] &= HiddenArmy.mask { $0 == rank } }
            }
        }
        var contacts = [Contact]()
        for step in history {
            guard case let .moved(from, to, battle) = step.event, let a = slots[from] else { return nil }
            masks[a.owner][a.index] &= Self.mobile
            if masks[a.owner][a.index] & Self.engineer != 0 {
                cells[from] = JunqiPiece(owner: a.owner, rank: .platoon)
                if !board.targets(from: from, for: a.owner, pieces: cells).contains(to) {
                    masks[a.owner][a.index] &= Self.engineer
                }
            }
            if let battle {
                guard let b = slots[to] else { return nil }
                contacts.append(Contact(attacker: a, defender: b, result: battle))
                for p in step.flags {
                    guard let f = slots[p] else { return nil }
                    masks[f.owner][f.index] &= Self.flag
                }
                // A dying commander always discloses its own flag.
                func casualty(_ slot: Slot) {
                    let disclosed = step.flags.contains { slots[$0]?.owner == slot.owner }
                    masks[slot.owner][slot.index] &= disclosed ? Self.commander : ~Self.commander
                }
                if battle == .defenderWins || battle == .bothRemoved { casualty(a) }
                if battle == .attackerWins || battle == .bothRemoved { casualty(b) }
            }
            JunqiBattle.apply(battle, from: from, to: to, on: &cells)
            if battle != .defenderWins { slots[to] = battle == .bothRemoved ? nil : a }
            slots[from] = nil
        }

        guard Self.reduce(&masks, contacts: contacts) else { return nil }
        self.slots = slots
        self.domains = masks
        self.contacts = contacts
    }

    /// One hypothesis per distinct supported rank of a live piece. As
    /// usual the contact reduction is necessary but not sufficient. Each
    /// hypothesis still has to pass a complete draw and public replay.
    func hypotheses(at point: Int) -> [DeploymentEvidence] {
        guard slots.indices.contains(point), let slot = slots[point] else { return [] }
        return JunqiRank.allCases.compactMap { rank in
            let allowed = domains[slot.owner][slot.index] & HiddenArmy.mask { $0 == rank }
            guard allowed != 0 else { return nil }
            var copy = self
            copy.domains[slot.owner][slot.index] = allowed
            guard Self.reduce(&copy.domains, contacts: contacts, previous: domains) else { return nil }
            return copy
        }
    }

    var armies: [HiddenArmy] {
        domains.indices.map { owner in
            let indices = slots.map { slot in slot.flatMap { $0.owner == owner ? $0.index : nil } ?? -1 }
            return HiddenArmy(slots: indices, allowed: domains[owner])
        }
    }

    /// Revisit contacts after each inventory reduction. During sampling,
    /// unchanged armies already have support from the parent node.
    private static func reduce(_ masks: inout [[UInt32]], contacts: [Contact],
                               previous: [[UInt32]] = []) -> Bool {
        var supported = previous.isEmpty ? Array(repeating: [], count: masks.count) : previous
        while true {
            for contact in contacts { contact.constrain(&masks) }
            if masks == supported { return true }
            for owner in masks.indices where masks[owner] != supported[owner] {
                guard let valid = HiddenArmy.support(masks[owner]) else { return false }
                supported[owner] = valid
            }
            masks = supported
        }
    }
}

extension DeploymentEvidence {
    // Physical copies of one rank are interchangeable in a battle.
    private static let copies = ranks.map { rank in HiddenArmy.mask { $0 == rank } }

    private func ambiguousContact(in masks: [[UInt32]]) -> Slot? {
        func choices(_ slot: Slot) -> Int {
            let domain = masks[slot.owner][slot.index]
            let same = Self.copies[domain.trailingZeroBitCount]
            return domain & ~same == 0 ? 0 : domain.nonzeroBitCount
        }
        var best: Slot?
        var count = Int.max
        for contact in contacts {
            let a = choices(contact.attacker), b = choices(contact.defender)
            guard a > 0, b > 0, min(a, b) < count else { continue }
            best = a <= b ? contact.attacker : contact.defender
            count = min(a, b)
        }
        return best
    }

    /// An edge surviving HiddenArmy.support occurs in a complete assignment.
    /// Draw a slot for each physical copy, preserving that property after
    /// every choice. The order starts with flag, mines and bombs, just as
    /// in deployment. The resulting frequencies are approximate.
    private static func fill<R: RandomNumberGenerator>(_ domains: [UInt32], using rng: inout R,
                                                       stopped: () -> Bool) -> [JunqiRank]? {
        var masks = domains
        for copy in ranks.indices {
            let bit = UInt32(1) << copy
            let slots = masks.indices.filter { masks[$0] & bit != 0 }
            if slots.allSatisfy({ masks[$0] & ~copies[copy] == 0 }) { continue }
            guard !stopped(), let index = slots.randomElement(using: &rng) else { return nil }
            masks[index] = bit
            guard let valid = HiddenArmy.support(masks) else { return nil }
            masks = valid
        }
        return masks.map { ranks[$0.trailingZeroBitCount] }
    }

    /// Resolve cross-army dependencies before filling independent inventories.
    /// Fixing either endpoint of every contact suffices, because reduction
    /// filters the opposite endpoint to ranks producing the observed battle.
    func draw<R: RandomNumberGenerator>(using rng: inout R, nodeLimit: Int,
                                        stopped: () -> Bool) -> [[JunqiRank]]? {
        var remaining = nodeLimit
        func visit(_ masks: [[UInt32]]) -> [[JunqiRank]]? {
            guard !stopped() else { return nil }
            guard let slot = ambiguousContact(in: masks) else {
                var layouts = [[JunqiRank]]()
                for army in masks {
                    guard let ranks = Self.fill(army, using: &rng, stopped: stopped) else { return nil }
                    layouts.append(ranks)
                }
                return layouts
            }
            let domain = masks[slot.owner][slot.index]
            var tried: UInt32 = 0
            let choices = Self.ranks.indices.filter { domain & (1 << $0) != 0 }
            for copy in choices.shuffled(using: &rng) {
                guard remaining > 0, !stopped() else { return nil }
                let group = Self.copies[copy]
                if group & tried != 0 { continue }
                tried |= group
                remaining -= 1
                var child = masks
                child[slot.owner][slot.index] &= group
                if Self.reduce(&child, contacts: contacts, previous: masks),
                   let deal = visit(child) { return deal }
            }
            return nil
        }
        guard remaining > 0 else { return nil }
        remaining -= 1 // Count the root and every attempted child, even a contradiction.
        return visit(domains)
    }
}
