import BoardKit

extension JunqiView {
    func coveredMove(for seat: Int, budget: PracticeBudget = PracticeBudget()) -> JunqiMove? {
        if Task.isCancelled { return nil }
        if variant == .hidden, let duel = HiddenDuel(view: self, seat: seat) {
            return duel.choose(budget: budget)
        }
        if seatCount == 4, let team = TeamTactics(view: self, seat: seat) {
            return team.choose(budget: budget)
        }
        return positionalMove(difficulty: .expert)
    }
}
