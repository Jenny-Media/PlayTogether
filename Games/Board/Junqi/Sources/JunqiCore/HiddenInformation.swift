import BoardKit

/// Information available to the current player after deployment. The only
/// input is that seat's projection, including its redacted opening and log.
struct HiddenInformation {
    private let view: JunqiView
    private var evidence: DeploymentEvidence

    init?(view: JunqiView) {
        guard let evidence = view.deploymentEvidence() else { return nil }
        self.view = view
        self.evidence = evidence
    }

    /// Rank copies supported by this seat's evidence, including captured
    /// identities in the inventory constraints. No sampled ranks are used.
    var supportedArmies: [HiddenArmy] { evidence.armies }

    /// Locally supported ranks of a possible attacker. Include each
    /// rank once even if several copies are still unaccounted for.
    func attackers(at point: Int) -> Set<JunqiRank> {
        guard let seat = view.viewer, view.pieces.indices.contains(point),
              let owner = view.pieces[point]?.owner, owner % 2 != seat % 2 else { return [] }
        return Set(evidence.armies[owner].options[point].filter(\.mobile))
    }

    /// Only opponents can be defenders. A partner's headquarters remain
    /// independent of the defender rank being tested.
    func defenderHypotheses(at point: Int) -> [HiddenInformation] {
        guard let seat = view.viewer, view.pieces.indices.contains(point),
              let owner = view.pieces[point]?.owner, owner % 2 != seat % 2 else { return [] }
        return evidence.hypotheses(at: point).map { conditioned in
            var model = self
            model.evidence = conditioned
            return model
        }
    }

    /// Sample one complete legal world. The node limit bounds backtracking
    /// across battles involving two concealed ranks. An exhausted search,
    /// cancellation or incompatible history yields no branch. In Team
    /// Hidden the caller may stratify a pair of untouched partner HQs.
    func sample<R: RandomNumberGenerator>(using rng: inout R, nodeLimit: Int = 128,
                                         budget: PracticeBudget = PracticeBudget(),
                                         partnerFlagAt point: Int? = nil) -> JunqiSimulator? {
        guard var bySeat = evidence.draw(using: &rng, nodeLimit: nodeLimit, stopped: { budget.shouldStop }),
              !budget.shouldStop else { return nil }
        if let point {
            guard view.variant == .teamHidden, let seat = view.viewer else { return nil }
            let partner = (seat + 2) % 4
            let candidates = view.flagCandidates()[partner]
            // Neither headquarters has moved or been attacked. Both slots
            // admit the same ranks. Recheck the entire deal after the swap.
            guard candidates.count == 2, candidates.contains(point),
                  let target = view.board.home(for: partner).firstIndex(of: point),
                  let flag = bySeat[partner].firstIndex(of: .flag) else { return nil }
            bySeat[partner].swapAt(target, flag)
        }
        let armies = bySeat.indices.map { bySeat[(view.startingSeat + $0) % view.seatCount] }
        // Never trust inferred ranks alone. Require legal moves, every public
        // disclosure and the same projected history through the current turn.
        let branch = view.simulation(armies: armies)
        return budget.shouldStop ? nil : branch
    }
}
