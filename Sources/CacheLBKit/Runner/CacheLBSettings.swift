import FileManagerProtocol
import XcslotKit

/// What a run is configured with. Each value comes from, in this order: its `XC_CACHE_LB_*` environment variable, the
/// repository's `.xcslot.json` (what is kept only), xc-cache-lb's user `config.json`, and then a default. The storage
/// limits are per repository because what a repository's build data weighs differs by orders of magnitude.
package struct CacheLBSettings: Equatable, Sendable {
    /// Where slots, candidates and logs live; fixed paths are what keep builds warm, so moving it makes everything cold.
    package var root: String
    /// Builds that run at once, and slots there are for them.
    package var slots: Int
    /// How long a build waits for a free slot, in seconds.
    package var waitSeconds: Int
    /// Storage limits from the environment, which beat every file.
    package var environmentStorage: CacheStorageConfig
    /// Storage limits from the user config.
    package var userStorage: CacheStorageConfig

    package init(
        root: String,
        slots: Int = 3,
        waitSeconds: Int = 3600,
        environmentStorage: CacheStorageConfig = CacheStorageConfig(),
        userStorage: CacheStorageConfig = CacheStorageConfig(),
    ) {
        self.root = root
        self.slots = slots
        self.waitSeconds = waitSeconds
        self.environmentStorage = environmentStorage
        self.userStorage = userStorage
    }

    /// The user config file: `XC_CACHE_LB_CONFIG`, else `$XDG_CONFIG_HOME/xc-cache-lb/config.json`.
    package static func configPath(_ environment: HostEnvironment) -> String {
        if let explicit = environment.variables["XC_CACHE_LB_CONFIG"] {
            return explicit
        }
        return (environment.variables["XDG_CONFIG_HOME"] ?? environment.home.appending(".config")).appending("xc-cache-lb", "config.json")
    }

    /// Reads the settings; a value that is not a number in range is a usage error, never silently replaced.
    package static func read(_ environment: HostEnvironment, fileManager: some FileManagerProtocol) throws -> CacheLBSettings {
        let user = try ConfigLoader(fileManager: fileManager).loadCacheLBUser(at: configPath(environment))
        let variables = environment.variables
        func number(_ name: String, _ range: ClosedRange<Int>) throws -> Int? {
            guard let text = variables[name] else {
                return nil
            }
            guard let value = Int(text), range.contains(value) else {
                throw XcslotError(.usageError, "\(name) must be a whole number from \(range.lowerBound) to \(range.upperBound), got '\(text)'")
            }
            return value
        }
        let fromEnvironment = try CacheStorageConfig(
            maxCandidates: number("XC_CACHE_LB_MAX_CANDIDATES", 1 ... 1000),
            maxPerSlot: number("XC_CACHE_LB_MAX_PER_SLOT", 1 ... 1000),
            maxAgeDays: number("XC_CACHE_LB_MAX_AGE_DAYS", 1 ... 3650),
            minFreeGB: number("XC_CACHE_LB_MIN_FREE_GB", 0 ... 100_000),
        )
        return try CacheLBSettings(
            root: variables["XC_CACHE_LB_HOME"] ?? user.root ?? environment.home.appending("Library", "Developer", "xc-cache-lb"),
            slots: number("XC_CACHE_LB_SLOTS", 1 ... 16) ?? user.slots ?? 3,
            waitSeconds: number("XC_CACHE_LB_WAIT", 0 ... 86400) ?? user.waitSeconds ?? 3600,
            environmentStorage: fromEnvironment,
            userStorage: user.cacheStorage,
        )
    }

    /// What is kept for a repository whose `.xcslot.json` says `project`.
    package func policy(project: CacheStorageConfig = CacheStorageConfig()) -> StoragePolicy {
        let chosen = environmentStorage.filled(by: project).filled(by: userStorage)
        let defaults = StoragePolicy()
        return StoragePolicy(
            maxCandidates: chosen.maxCandidates ?? defaults.maxCandidates,
            maxPerSlot: chosen.maxPerSlot ?? defaults.maxPerSlot,
            maxAgeDays: Double(chosen.maxAgeDays ?? Int(defaults.maxAgeDays)),
            minFreeBytes: chosen.minFreeGB.map { Int64($0) << 30 } ?? defaults.minFreeBytes,
        )
    }
}
