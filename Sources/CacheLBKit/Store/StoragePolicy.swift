/// How much a repository may keep. Candidates are APFS clones that share blocks, so bytes cannot be attributed to
/// one of them; the limits are counts, age, and a floor on the volume's free space.
package struct StoragePolicy: Equatable, Sendable {
    /// Candidates kept for the repository.
    package var maxCandidates = 12
    /// Candidates kept at one slot's path.
    package var maxPerSlot = 4
    /// Days a candidate is kept without a build starting from it.
    package var maxAgeDays = 14.0
    /// Free bytes the volume keeps; below it candidates are removed, least valuable first.
    package var minFreeBytes: Int64 = 10 << 30

    package init(maxCandidates: Int = 12, maxPerSlot: Int = 4, maxAgeDays: Double = 14, minFreeBytes: Int64 = 10 << 30) {
        self.maxCandidates = maxCandidates
        self.maxPerSlot = maxPerSlot
        self.maxAgeDays = maxAgeDays
        self.minFreeBytes = minFreeBytes
    }
}
