import Foundation

/// A saved state of a slot after a successful build: its sources, its DerivedData and what the build used. It is
/// immutable once published; only the usage counters are updated, when a build starts from it.
package struct CandidateRecord: Codable, Equatable, Sendable, Identifiable {
    /// A name that sorts by creation time.
    package let id: String
    /// The slot whose path the build ran at; the candidate is only warm there.
    package let slot: Int
    /// The worktree the build was of.
    package let worktree: String
    /// The commit of that worktree.
    package let head: String
    /// Every key a build in this lineage finished successfully.
    package let keys: [BuildKey]
    /// Every action word those builds ran.
    package let actions: [String]
    /// When it was published, in milliseconds since the epoch.
    package let createdAt: Double
    /// How long the build that made it took, in milliseconds.
    package let buildMilliseconds: Double
    /// Source files that build compiled.
    package let compiledFiles: Int
    /// When a build last started from it, in milliseconds since the epoch.
    package var lastPickedAt: Double
    /// How many builds started from it.
    package var hits: Int
    /// The compile work those builds were estimated to save, in source files.
    package var savedUnits: Double
    /// How much more those builds compiled than was estimated for them, smoothed, 1 when they never did. A candidate
    /// that has under-delivered counts as farther in the next comparison; one that over-delivered is not rewarded, so
    /// a candidate with history never beats an equal one without.
    package var calibration: Double

    package init(
        id: String,
        slot: Int,
        worktree: String,
        head: String,
        keys: [BuildKey],
        actions: [String],
        createdAt: Double,
        buildMilliseconds: Double,
        compiledFiles: Int,
        lastPickedAt: Double? = nil,
        hits: Int = 0,
        savedUnits: Double = 0,
        calibration: Double = 1,
    ) {
        self.id = id
        self.slot = slot
        self.worktree = worktree
        self.head = head
        self.keys = keys
        self.actions = actions
        self.createdAt = createdAt
        self.buildMilliseconds = buildMilliseconds
        self.compiledFiles = compiledFiles
        self.lastPickedAt = lastPickedAt ?? createdAt
        self.hits = hits
        self.savedUnits = savedUnits
        self.calibration = calibration
    }
}
