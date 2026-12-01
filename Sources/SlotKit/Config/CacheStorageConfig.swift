/// How much xc-cache-lb may keep for a repository, as a config file states it. A key that is not given stays nil, so
/// the next source (the user config, then the default) decides it.
package struct CacheStorageConfig: Equatable, Sendable {
    /// Candidates kept for the repository.
    package var maxCandidates: Int?
    /// Candidates kept at one slot's path.
    package var maxPerSlot: Int?
    /// Days a candidate is kept without a build starting from it.
    package var maxAgeDays: Int?
    /// Free gigabytes the volume keeps.
    package var minFreeGB: Int?

    package init(maxCandidates: Int? = nil, maxPerSlot: Int? = nil, maxAgeDays: Int? = nil, minFreeGB: Int? = nil) {
        self.maxCandidates = maxCandidates
        self.maxPerSlot = maxPerSlot
        self.maxAgeDays = maxAgeDays
        self.minFreeGB = minFreeGB
    }

    /// Reads the `cacheStorage` object; its problems are reported with `prefix`.
    static func read(_ value: JSONValue, prefix: String) -> (config: CacheStorageConfig, problems: [String]) {
        var fields = ConfigFields(value, prefix: prefix)
        let config = CacheStorageConfig(
            maxCandidates: fields.optionalInteger("maxCandidates", in: 1 ... 1000),
            maxPerSlot: fields.optionalInteger("maxPerSlot", in: 1 ... 1000),
            maxAgeDays: fields.optionalInteger("maxAgeDays", in: 1 ... 3650),
            minFreeGB: fields.optionalInteger("minFreeGB", in: 0 ... 100_000),
        )
        return (config, fields.finish())
    }

    /// This one, with every key it leaves out taken from `fallback`.
    package func filled(by fallback: CacheStorageConfig) -> CacheStorageConfig {
        CacheStorageConfig(
            maxCandidates: maxCandidates ?? fallback.maxCandidates,
            maxPerSlot: maxPerSlot ?? fallback.maxPerSlot,
            maxAgeDays: maxAgeDays ?? fallback.maxAgeDays,
            minFreeGB: minFreeGB ?? fallback.minFreeGB,
        )
    }
}

/// The per-user settings of xc-cache-lb, in its own `config.json`.
package struct CacheLBUserConfig: Equatable, Sendable {
    /// Builds that run at once.
    package var slots: Int?
    /// How long a build waits for a free slot, in seconds.
    package var waitSeconds: Int?
    /// Where slots, candidates and logs live.
    package var root: String?
    /// What is kept, for every repository that does not say otherwise.
    package var cacheStorage = CacheStorageConfig()

    package init(slots: Int? = nil, waitSeconds: Int? = nil, root: String? = nil, cacheStorage: CacheStorageConfig = CacheStorageConfig()) {
        self.slots = slots
        self.waitSeconds = waitSeconds
        self.root = root
        self.cacheStorage = cacheStorage
    }

    /// Reads and validates a config document; the returned problems are empty when it is valid.
    static func read(_ document: JSONValue) -> (config: CacheLBUserConfig, problems: [String]) {
        var fields = ConfigFields(document)
        var config = CacheLBUserConfig(
            slots: fields.optionalInteger("slots", in: 1 ... 16),
            waitSeconds: fields.optionalInteger("waitSeconds", in: 0 ... 86400),
            root: fields.optionalString("root"),
        )
        if let storage = fields.object("cacheStorage") {
            let (read, problems) = CacheStorageConfig.read(storage, prefix: "cacheStorage.")
            config.cacheStorage = read
            fields.addProblems(problems)
        }
        return (config, fields.finish())
    }
}
