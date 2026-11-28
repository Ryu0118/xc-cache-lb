/// What a housekeeping pass removed.
package struct SweepResult: Equatable, Sendable, Codable {
    /// Folders of repositories that no longer exist.
    package var orphanedRepos: [String] = []
    /// Slots above the configured count that sat unused for a day.
    package var expiredSlots: [String] = []

    package init(orphanedRepos: [String] = [], expiredSlots: [String] = []) {
        self.orphanedRepos = orphanedRepos
        self.expiredSlots = expiredSlots
    }
}
