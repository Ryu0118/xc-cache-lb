/// The per-user settings in `config.json`.
package struct UserConfig: Equatable, Sendable {
    /// Warm slots kept per repository.
    package var slots = 3
    /// Heavy commands running at once on this Mac, across repositories.
    package var maxConcurrent = 3
    /// How long a command waits for a free slot before failing with `slots_busy`.
    package var waitSeconds = 3600
    /// Where slots live; fixed paths are what keeps DerivedData warm, so moving this makes every slot cold.
    package var root: String?

    package init(slots: Int = 3, maxConcurrent: Int = 3, waitSeconds: Int = 3600, root: String? = nil) {
        self.slots = slots
        self.maxConcurrent = maxConcurrent
        self.waitSeconds = waitSeconds
        self.root = root
    }

    /// Reads and validates a config document; the returned problems are empty when it is valid.
    static func read(_ document: JSONValue) -> (config: UserConfig, problems: [String]) {
        var fields = ConfigFields(document)
        let config = UserConfig(
            slots: fields.integer("slots", in: 1 ... 16, default: 3),
            maxConcurrent: fields.integer("maxConcurrent", in: 1 ... 32, default: 3),
            waitSeconds: fields.minimumInteger("waitSeconds", minimum: 0, default: 3600),
            root: fields.optionalString("root"),
        )
        return (config, fields.finish())
    }
}
