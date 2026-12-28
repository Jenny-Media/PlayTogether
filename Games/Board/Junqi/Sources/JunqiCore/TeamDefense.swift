/// Candidate partner moves during a four-seat rotation. Only the acting
/// player's evidence is available. Rank copies give an estimate of coverage,
/// not a probability distribution over complete deals.
struct TeamDefense {
    static let full = 100_000

    private struct Plan {
        let from, to: Int
        let route: JunqiRank
        let coverage: Int
        let takesFlag: Bool
        let adjacent: Bool
    }

    private let plans: [Plan]
    private let board: JunqiBoard
    private let partner: Int

    init(board: JunqiBoard, position: [JunqiPiece?], partner: Int, army: HiddenArmy,
         flags: [(point: Int, known: Bool)], attackers: [Int], later: HiddenArmy) {
        self.board = board
        self.partner = partner
        var plans = [Plan]()
        let target = attackers.count == 1 ? attackers.first : nil
        var empty = [JunqiPiece?](repeating: nil, count: position.count)
        for p in board.points where position[p]?.owner == partner && !board.headquarters.contains(p) {
            let ranks = army.options[p]
            let mobile = ranks.count(where: \.mobile)
            guard mobile > 0 else { continue }
            func adjacent(_ t: Int) -> Bool {
                let w = board.columns
                return abs(p / w - t / w) + abs(p % w - t % w) == 1
            }
            // A headquarters has only direct roads. An unconfirmed flag
            // is in one of two headquarters, regardless of decoy rank count.
            for flag in flags where adjacent(flag.point) {
                let share = Self.full * mobile / ranks.count / (flag.known ? 1 : 2)
                plans.append(Plan(from: p, to: flag.point, route: .platoon, coverage: share,
                                  takesFlag: true, adjacent: true))
            }
            // Two distinct attackers cannot both be removed in one move.
            guard let target else { continue }
            let victims = later.options[target]
            for route in [JunqiRank.platoon, .engineer] {
                if route == .engineer && !ranks.contains(.engineer) { continue }
                // The next player can open or obstruct a railway. Eliminate
                // impossible routes here and check occupancy after each reply.
                empty[p] = JunqiPiece(owner: partner, rank: route)
                let reachable = board.targets(from: p, for: partner, pieces: empty).contains(target)
                empty[p] = nil
                guard reachable else { continue }
                var wins = 0
                for rank in ranks where rank.mobile && (route != .engineer || rank == .engineer) {
                    wins += victims.count { JunqiBattle.resolve(rank, against: $0) != .defenderWins }
                }
                guard wins > 0 else { continue }
                // Even on a bent railway include non-engineers in the
                // denominator. They cannot make the proposed interception.
                let share = Self.full * wins / (ranks.count * victims.count)
                plans.append(Plan(from: p, to: target, route: route, coverage: share,
                                  takesFlag: false, adjacent: adjacent(target)))
                if adjacent(target) { break }
            }
        }
        self.plans = plans.sorted { $0.coverage > $1.coverage }
    }

    /// Choose one reachable plan. Do not combine mutually exclusive ranks
    /// or use the best move for each possible hidden defender separately.
    func coverage(on position: [JunqiPiece?], mustWin: Bool) -> Int {
        var probe = position
        for plan in plans where (!mustWin || plan.takesFlag) && position[plan.from]?.owner == partner {
            if plan.adjacent { return plan.coverage }
            probe[plan.from] = JunqiPiece(owner: partner, rank: plan.route)
            if board.targets(from: plan.from, for: partner, pieces: probe).contains(plan.to) {
                return plan.coverage
            }
        }
        return 0
    }
}
