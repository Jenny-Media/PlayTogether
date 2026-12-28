/// Legal first steps on the acting seat's projected board. An intervening
/// move can invalidate at most one step from distinct origins to distinct
/// exits. A capture on an origin cannot also occupy an exit, since the
/// origins are friendly and were never legal destinations.
struct TeamMobility {
    private(set) var independent = 0
    private(set) var canPlay = false
    private(set) var canRecover = false
    private(set) var engineerThreat = true
    private var capture: Int?
    private var camp: Int?

    init(board: JunqiBoard, position: [JunqiPiece?], seat: Int, origins: [Int]) {
        var reserved = [Int]()
        for p in origins where position[p]?.owner == seat && position[p]?.rank?.mobile == true {
            // Only headquarters lock a mobile rank permanently. Other
            // obstructions may still clear during the rotation.
            guard !board.headquarters.contains(p) else { continue }
            canRecover = true
            let exits = board.exits(from: p, for: seat, pieces: position)
            guard let first = exits.first else { continue }
            // An enemy occupying a non-camp exit is still attackable.
            // Multiple mobile origins could share a single empty camp.
            if !canPlay {
                // Only engineers can turn on a rail. A bent attack that
                // loses to our last piece cannot immobilize it. Camps
                // have no rails and can only be occupied by a direct step.
                if let rank = position[p]?.rank {
                    engineerThreat = JunqiBattle.resolve(.engineer, against: rank) != .defenderWins
                }
                capture = board.camps.contains(p) ? nil : p
                camp = board.camps.contains(first) ? first : nil
            } else {
                capture = nil
            }
            if exits.count != 1 || camp != first { camp = nil }
            canPlay = true
            if let distinct = exits.first(where: { !reserved.contains($0) }) {
                reserved.append(distinct)
                independent += 1
                if independent == 4 { break }
            }
        }
    }

    /// Only these destinations can strand us on the very next move.
    /// When already blocked we must check whether the move frees a piece.
    func needsCheck(at target: Int) -> Bool {
        !canPlay || target == capture || target == camp
    }

    func canThreaten(from p: Int, board: JunqiBoard) -> Bool {
        !canPlay || capture.map { board.mayReach(from: p, to: $0, turning: engineerThreat) } == true
            || camp.map { board.mayReach(from: p, to: $0) } == true
    }

    var secure: Bool { canPlay && capture == nil && camp == nil }
}
