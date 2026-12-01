/// One command that must run in the slot before the build when its inputs changed.
package struct PrepareStepConfig: Equatable, Sendable {
    /// The step's name, shown in output and used as its key in the slot state.
    package let name: String
    /// The command and its arguments, run in the slot's copy of the repository root.
    package let run: [String]
    /// Git pathspecs of the files whose content decides whether the step runs again.
    package let inputs: [String]
    /// Names of generated directories; files in them rewritten with identical content keep their old mtime.
    package let outputs: [String]
}

/// The per-repository settings in `.xcslot.json`.
package struct ProjectConfig: Equatable, Sendable {
    /// Steps run in the slot before a command, in order.
    package var prepare: [PrepareStepConfig] = []
    /// Git pathspecs of ignored files that are build inputs and must reach the slot.
    package var includeIgnored = ["*.xcconfig"]
    /// What xc-cache-lb keeps for this repository; xcslot ignores it.
    package var cacheStorage = CacheStorageConfig()

    package init(prepare: [PrepareStepConfig] = [], includeIgnored: [String] = ["*.xcconfig"], cacheStorage: CacheStorageConfig = CacheStorageConfig()) {
        self.prepare = prepare
        self.includeIgnored = includeIgnored
        self.cacheStorage = cacheStorage
    }

    /// Reads and validates a project document; the returned problems are empty when it is valid.
    static func read(_ document: JSONValue) -> (config: ProjectConfig, problems: [String]) {
        var fields = ConfigFields(document)
        var steps: [PrepareStepConfig] = []
        for (index, item) in fields.objects("prepare").enumerated() {
            var step = ConfigFields(item, prefix: "prepare[\(index)].")
            steps.append(PrepareStepConfig(
                name: step.requiredString("name"),
                run: step.strings("run", atLeast: 1, default: nil),
                inputs: step.strings("inputs", atLeast: 1, default: nil),
                outputs: step.strings("outputs", atLeast: 0, default: []),
            ))
            fields.addProblems(step.finish())
        }
        var ignored = ["*.xcconfig"]
        if let sync = fields.object("sync") {
            var syncFields = ConfigFields(sync, prefix: "sync.")
            ignored = syncFields.strings("includeIgnored", atLeast: 0, default: ["*.xcconfig"])
            fields.addProblems(syncFields.finish())
        }
        var storage = CacheStorageConfig()
        if let value = fields.object("cacheStorage") {
            let (read, problems) = CacheStorageConfig.read(value, prefix: "cacheStorage.")
            storage = read
            fields.addProblems(problems)
        }
        return (ProjectConfig(prepare: steps, includeIgnored: ignored, cacheStorage: storage), fields.finish())
    }
}
