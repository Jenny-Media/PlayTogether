/// The two pieces in a team battle can both be hidden from the viewer.
/// Retain their original deployment identities, including after capture.
/// Propagate compatible ranks across battles and enforce each inventory
/// separately. Cycles between armies can leave extra possibilities.
enum TeamEvidence {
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

    static func armies(board: JunqiBoard, opening: [JunqiPiece?], history: [JunqiStep]) -> [HiddenArmy]? {
        var cells = opening
        var slots = [Slot?](repeating: nil, count: cells.count)
        var masks = Array(repeating: HiddenArmy.initial, count: 4)
        for owner in 0..<4 {
            for (i, p) in board.home(for: owner).enumerated() {
                slots[p] = Slot(owner: owner, index: i)
                if let rank = opening[p]?.rank { masks[owner][i] &= HiddenArmy.mask { $0 == rank } }
            }
        }
        var contacts = [Contact]()
        for step in history {
            guard case let .moved(from, to, battle) = step.event, let a = slots[from] else { return nil }
            masks[a.owner][a.index] &= mobile
            if masks[a.owner][a.index] & engineer != 0 {
                cells[from] = JunqiPiece(owner: a.owner, rank: .platoon)
                if !board.targets(from: from, for: a.owner, pieces: cells).contains(to) {
                    masks[a.owner][a.index] &= engineer
                }
            }
            if let battle {
                guard let b = slots[to] else { return nil }
                contacts.append(Contact(attacker: a, defender: b, result: battle))
                for p in step.flags {
                    guard let f = slots[p] else { return nil }
                    masks[f.owner][f.index] &= flag
                }
                // A dying commander always discloses its own flag.
                func casualty(_ slot: Slot) {
                    let disclosed = step.flags.contains { slots[$0]?.owner == slot.owner }
                    masks[slot.owner][slot.index] &= disclosed ? commander : ~commander
                }
                if battle == .defenderWins || battle == .bothRemoved { casualty(a) }
                if battle == .attackerWins || battle == .bothRemoved { casualty(b) }
            }
            JunqiBattle.apply(battle, from: from, to: to, on: &cells)
            if battle != .defenderWins { slots[to] = battle == .bothRemoved ? nil : a }
            slots[from] = nil
        }

        // Every iteration removes at least one possibility or terminates.
        var supported = [[UInt32]](repeating: [], count: 4)
        repeat {
            for contact in contacts { contact.constrain(&masks) }
            if masks == supported { break }
            for owner in masks.indices where masks[owner] != supported[owner] {
                guard let valid = HiddenArmy.support(masks[owner]) else { return nil }
                supported[owner] = valid
            }
            masks = supported
        } while true
        return masks.indices.map { owner in
            let indices = slots.map { slot in slot.flatMap { $0.owner == owner ? $0.index : nil } ?? -1 }
            return HiddenArmy(slots: indices, allowed: masks[owner])
        }
    }
}
