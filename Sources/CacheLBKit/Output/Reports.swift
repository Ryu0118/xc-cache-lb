import Foundation

/// One saved candidate as `status` shows it.
package struct CandidateInfo: Codable, Equatable, Sendable {
    /// The candidate's id.
    package let id: String
    /// The slot whose path it is warm at.
    package let slot: Int
    /// The worktree it was built from.
    package let worktree: String
    /// The commit of that worktree.
    package let head: String
    /// The build keys it can serve.
    package let builds: [String]
    /// When it was made, ISO 8601.
    package let created: String
    /// When a build last started from it, ISO 8601.
    package let lastPicked: String
    /// How many builds started from it.
    package let hits: Int
    /// How much it is worth keeping.
    package let value: Double
    /// Whether a running build holds it, which keeps it from being removed.
    package let inUse: Bool
}

/// One slot as `status` shows it.
package struct LBSlotInfo: Codable, Equatable, Sendable {
    /// The slot's number.
    package let number: Int
    /// The slot's folder.
    package let path: String
    /// Whether a build holds it now.
    package let busy: Bool
    /// What holds it, when busy.
    package let holder: String?
    /// The candidate the folder still equals.
    package let holds: String?
}

/// What `status` prints.
package struct CacheStatusReport: Codable, Equatable, Sendable {
    /// The repository's main checkout.
    package let repository: String
    /// Where its slots and candidates live.
    package let directory: String
    /// The slots.
    package let slots: [LBSlotInfo]
    /// The saved candidates, newest first.
    package let candidates: [CandidateInfo]
    /// The most candidates kept.
    package let maxCandidates: Int
    /// What the storage policy would remove now.
    package let pending: [String]
}

/// One way a build could start, as `plan` shows it.
package struct PlanOption: Codable, Equatable, Sendable {
    /// The slot it would run in.
    package let slot: Int
    /// Whether a build holds that slot now.
    package let busy: Bool
    /// The candidate it would start from; nil starts cold.
    package let candidate: String?
    /// The worktree that candidate was built from.
    package let candidateWorktree: String?
    /// Source files the build would still have to compile, estimated.
    package let estimatedFiles: Double
    /// Source files in the tree.
    package let totalFiles: Double
    /// About how long that would take, from how long the largest recorded build took per source file it compiled.
    package let estimatedSeconds: Double?
    /// Files whose content differs from the candidate's.
    package let changedFiles: Int
    /// Whether this is the option a build started now would take.
    package let chosen: Bool
}

/// What `plan` prints: how a build started now would pick its cache, with nothing taken or changed.
package struct PlanReport: Codable, Equatable, Sendable {
    /// The build key, as a line.
    package let build: String
    /// The action words.
    package let actions: [String]
    /// The worktree.
    package let worktree: String
    /// Every option, best first.
    package let options: [PlanOption]
}

/// What `prune` prints.
package struct PruneReport: Codable, Equatable, Sendable {
    /// Whether nothing was removed because `--dry-run` was given.
    package let dryRun: Bool
    /// The candidates removed, or that would be.
    package let removed: [String]
    /// Folders of repositories removed by `--sweep`: gone, or idle for longer than they keep.
    package let sweptRepositories: [String]
    /// Slots removed by `--sweep` from repositories still in use.
    package let sweptSlots: [String]
}
