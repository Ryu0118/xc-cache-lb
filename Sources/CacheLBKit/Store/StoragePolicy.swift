/// How much a repository may keep. Candidates are APFS clones that share blocks, so bytes cannot be attributed to
/// one of them; the limits are counts, age, and a floor on the volume's free space. The floor is what bounds the bytes:
/// below it, candidates are removed until the volume has room again.
package struct StoragePolicy: Equatable, Sendable {
    /// Candidates kept for the repository.
    package var maxCandidates = 12
    /// Candidates kept at one slot's path.
    package var maxPerSlot = 4
    /// Days a candidate is kept without a build starting from it.
    package var maxAgeDays = 14.0
    /// Free bytes the volume keeps; below it candidates are removed, least valuable first. Nil keeps the default,
    /// which scales with the volume (`minimumFreeBytes(volumeBytes:)`).
    package var minFreeBytes: Int64?

    /// The default floor never goes below this: one saved cache of a large app is tens of gigabytes.
    private static let defaultFloorBytes: Int64 = 50 << 30
    /// The default floor is at least this share of the volume.
    private static let defaultFloorDivisor: Int64 = 10

    package init(maxCandidates: Int = 12, maxPerSlot: Int = 4, maxAgeDays: Double = 14, minFreeBytes: Int64? = nil) {
        self.maxCandidates = maxCandidates
        self.maxPerSlot = maxPerSlot
        self.maxAgeDays = maxAgeDays
        self.minFreeBytes = minFreeBytes
    }

    /// The free bytes to keep on a volume of `volumeBytes`: the configured floor, or else the larger of 50 GiB and a
    /// tenth of the volume (50 GiB when the volume's size cannot be read).
    package func minimumFreeBytes(volumeBytes: Int64?) -> Int64 {
        if let minFreeBytes {
            return minFreeBytes
        }
        return max(Self.defaultFloorBytes, (volumeBytes ?? 0) / Self.defaultFloorDivisor)
    }
}
