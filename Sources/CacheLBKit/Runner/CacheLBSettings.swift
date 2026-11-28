import XcslotKit

/// What a run is configured with, read from `XC_CACHE_LB_*` environment variables so that there is nothing to install.
package struct CacheLBSettings: Equatable, Sendable {
    /// Where slots, candidates and logs live; fixed paths are what keep builds warm, so moving it makes everything cold.
    package var root: String
    /// Builds that run at once, and slots there are for them.
    package var slots: Int
    /// How long a build waits for a free slot, in seconds.
    package var waitSeconds: Int
    /// What is kept.
    package var policy: StoragePolicy

    package init(root: String, slots: Int = 3, waitSeconds: Int = 3600, policy: StoragePolicy = StoragePolicy()) {
        self.root = root
        self.slots = slots
        self.waitSeconds = waitSeconds
        self.policy = policy
    }

    /// Reads the settings; a value that is not a number in range is a usage error, never silently replaced.
    package static func read(_ environment: HostEnvironment) throws -> CacheLBSettings {
        let variables = environment.variables
        func number(_ name: String, _ range: ClosedRange<Int>, _ fallback: Int) throws -> Int {
            guard let text = variables[name] else {
                return fallback
            }
            guard let value = Int(text), range.contains(value) else {
                throw XcslotError(.usageError, "\(name) must be a whole number from \(range.lowerBound) to \(range.upperBound), got '\(text)'")
            }
            return value
        }
        let policy = try StoragePolicy(
            maxCandidates: number("XC_CACHE_LB_MAX_CANDIDATES", 1 ... 1000, 12),
            maxPerSlot: number("XC_CACHE_LB_MAX_PER_SLOT", 1 ... 1000, 4),
            maxAgeDays: Double(number("XC_CACHE_LB_MAX_AGE_DAYS", 1 ... 3650, 14)),
            minFreeBytes: Int64(number("XC_CACHE_LB_MIN_FREE_GB", 0 ... 100_000, 10)) << 30,
        )
        return try CacheLBSettings(
            root: variables["XC_CACHE_LB_HOME"] ?? environment.home.appending("Library", "Developer", "xc-cache-lb"),
            slots: number("XC_CACHE_LB_SLOTS", 1 ... 16, 3),
            waitSeconds: number("XC_CACHE_LB_WAIT", 0 ... 86400, 3600),
            policy: policy,
        )
    }
}
