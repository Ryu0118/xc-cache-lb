/// A saved candidate together with the inputs it was built from.
package struct StoredCandidate: Equatable, Sendable {
    /// The candidate.
    package let record: CandidateRecord
    /// Its build inputs.
    package let manifest: InputManifest

    package init(record: CandidateRecord, manifest: InputManifest) {
        self.record = record
        self.manifest = manifest
    }
}

/// A slot that can take a build now.
package struct FreeSlot: Equatable, Sendable {
    /// The slot's number.
    package let number: Int
    /// The candidate the slot's directory holds unchanged, if any.
    package let resident: String?
    /// How many candidates are saved at the slot's path.
    package let occupancy: Int

    package init(number: Int, resident: String? = nil, occupancy: Int = 0) {
        self.number = number
        self.resident = resident
        self.occupancy = occupancy
    }
}

/// What the build wants.
package struct SelectionRequest: Equatable, Sendable {
    /// The build's key.
    package let key: BuildKey
    /// The build's action words.
    package let actions: Set<String>
    /// The worktree to build.
    package let worktree: String
    /// Its build inputs.
    package let manifest: InputManifest

    package init(key: BuildKey, actions: Set<String>, worktree: String, manifest: InputManifest) {
        self.key = key
        self.actions = actions
        self.worktree = worktree
        self.manifest = manifest
    }
}

/// Picks where a build starts: among the free slots and the candidates saved at their paths, the pair that leaves the
/// least work. Nothing but the estimated work decides, except that near-equal options go to the build's own worktree.
package struct CandidateSelector: Sendable {
    /// Options whose estimated work is within this many source files of the best are treated as equal.
    private static let minimumTolerance = 0.5

    private let knowledge: BuildKnowledge

    /// A selector that estimates with what earlier builds taught.
    package init(knowledge: BuildKnowledge) {
        self.knowledge = knowledge
    }

    /// Every option, best first. A candidate that never built the request's key is not an option, however few of its
    /// files differ; a cold slot is always one.
    package func rank(_ request: SelectionRequest, slots: [FreeSlot], candidates: [StoredCandidate]) -> [RankedOption] {
        let sources = request.manifest.blobs.keys.filter { InputKind.of($0) == .source }
        let estimator = ImpactEstimator(knowledge: knowledge, sourcePaths: Array(sources))
        let total = estimator.estimate(changes: []).total
        let cold = ImpactEstimate(units: total, total: total, changedFiles: request.manifest.blobs.count, globalChange: false)
        var options: [RankedOption] = []
        for slot in slots {
            let here = candidates.filter { $0.record.slot == slot.number && $0.record.keys.contains(request.key) }
            options += here.map { option(for: $0, in: slot, request: request, estimator: estimator) }
            options.append(RankedOption(slot: slot.number, candidate: nil, estimate: cold, actionUnits: 0, resident: false, occupancy: slot.occupancy))
        }
        let best = options.map(\.cost).min() ?? 0
        let tolerance = max(Self.minimumTolerance, total * 0.01)
        let tied = options.filter { $0.cost <= best + tolerance }
        let rest = options.filter { $0.cost > best + tolerance }
        return tied.sorted { Self.precedes($0, $1, request: request) } + rest.sorted { $0.cost < $1.cost }
    }

    /// The best option, or nil when no slot is free.
    package func choose(_ request: SelectionRequest, slots: [FreeSlot], candidates: [StoredCandidate]) -> RankedOption? {
        rank(request, slots: slots, candidates: candidates).first
    }

    private func option(for stored: StoredCandidate, in slot: FreeSlot, request: SelectionRequest, estimator: ImpactEstimator) -> RankedOption {
        let estimate = estimator.estimate(changes: request.manifest.changes(from: stored.manifest))
        let action = BuildAction.distance(request.actions, from: Set(stored.record.actions)) * estimate.total
        return RankedOption(slot: slot.number, candidate: stored.record, estimate: estimate, actionUnits: action, resident: slot.resident == stored.record.id, occupancy: slot.occupancy)
    }

    /// Among near-equal options: a candidate over a cold slot, the one the slot already holds (no restore, no re-plan), the build's own worktree, the newer and the more useful
    /// candidate, the emptier slot for a cold start, then the lower slot and id so the order is deterministic.
    private static func precedes(_ lhs: RankedOption, _ rhs: RankedOption, request: SelectionRequest) -> Bool {
        let left = priority(lhs, request: request)
        let right = priority(rhs, request: request)
        if left != right {
            return left.lexicographicallyPrecedes(right) { $0 > $1 }
        }
        return (lhs.occupancy, lhs.slot, lhs.candidate?.id ?? "") < (rhs.occupancy, rhs.slot, rhs.candidate?.id ?? "")
    }

    private static func priority(_ option: RankedOption, request: SelectionRequest) -> [Double] {
        guard let candidate = option.candidate else {
            return [0, 0, 0, 0, 0]
        }
        return [1, option.resident ? 1 : 0, candidate.worktree == request.worktree ? 1 : 0, candidate.createdAt, Double(candidate.hits)]
    }
}
