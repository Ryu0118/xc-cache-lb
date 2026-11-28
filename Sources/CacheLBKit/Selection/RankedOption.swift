/// One way to start a build: a free slot, with a candidate restored into it or with nothing.
package struct RankedOption: Equatable, Sendable {
    /// The slot the build would run in.
    package let slot: Int
    /// The candidate it would start from; nil starts cold.
    package let candidate: CandidateRecord?
    /// What the build is estimated to have left to do.
    package let estimate: ImpactEstimate
    /// The extra work the build's action needs beyond what the candidate built, in source files.
    package let actionUnits: Double
    /// Whether the slot already holds exactly this candidate, so nothing needs restoring.
    package let resident: Bool
    /// How many candidates are saved at the slot's path.
    package let occupancy: Int

    /// What switching to a candidate costs beyond the files it leaves to compile, as a share of a cold build. On a
    /// project with a large package graph, Xcode plans the build again after a candidate is restored (measured on a
    /// 26,000-file workspace: a restored candidate re-planned, a slot that already held it did not), so staying put is
    /// worth a little.
    package static let restoreShare = 0.01

    package init(slot: Int, candidate: CandidateRecord?, estimate: ImpactEstimate, actionUnits: Double, resident: Bool, occupancy: Int = 0) {
        self.occupancy = occupancy
        self.slot = slot
        self.candidate = candidate
        self.estimate = estimate
        self.actionUnits = actionUnits
        self.resident = resident
    }

    /// The estimated work left, in source files, scaled by how this candidate's earlier starts turned out, plus what
    /// restoring it costs when the slot does not already hold it.
    package var cost: Double {
        let restore = candidate != nil && !resident ? estimate.total * Self.restoreShare : 0
        return min(estimate.units * (candidate?.calibration ?? 1) + actionUnits + restore, estimate.total)
    }
}
