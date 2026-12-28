import BoardKit

/// Information available to the current player after deployment. The only
/// input is that seat's projection, including its redacted opening and log.
struct HiddenInformation {
    private let view: JunqiView
    private let evidence: DeploymentEvidence

    init?(view: JunqiView) {
        guard let evidence = view.deploymentEvidence() else { return nil }
        self.view = view
        self.evidence = evidence
    }

    /// Sample one complete legal world. The node limit bounds backtracking
    /// across battles involving two concealed ranks. An exhausted search,
    /// cancellation or incompatible history yields no branch.
    func sample<R: RandomNumberGenerator>(using rng: inout R, nodeLimit: Int = 128,
                                         budget: PracticeBudget = PracticeBudget()) -> JunqiSimulator? {
        guard let bySeat = evidence.draw(using: &rng, nodeLimit: nodeLimit, stopped: { budget.shouldStop }),
              !budget.shouldStop else { return nil }
        let armies = bySeat.indices.map { bySeat[(view.startingSeat + $0) % view.seatCount] }
        // Never trust inferred ranks alone. Require legal moves, every public
        // disclosure and the same projected history through the current turn.
        let branch = view.simulation(armies: armies)
        return budget.shouldStop ? nil : branch
    }
}
