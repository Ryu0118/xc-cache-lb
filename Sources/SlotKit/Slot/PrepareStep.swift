/// A command that must run in the slot before the build when its inputs changed, such as `tuist generate`.
package struct PrepareStep: Equatable, Sendable {
    /// The step's name, used as its key in the slot state.
    package let name: String
    /// The command and its arguments.
    package let argv: [String]
    /// Absolute directory in the slot to run in.
    package let directory: String
    /// Absolute paths whose content decides whether the step runs again.
    package let inputs: [String]
    /// Extra text folded into the key, such as the list of source files a generator globs.
    package let salt: String
    /// Names of generated directories under `directory`; a step whose outputs are all missing runs again.
    package let outputs: [String]
    /// Paths that must exist for the step to count as done.
    package let requires: [String]

    package init(
        name: String,
        argv: [String],
        directory: String,
        inputs: [String],
        salt: String = "",
        outputs: [String],
        requires: [String] = [],
    ) {
        self.name = name
        self.argv = argv
        self.directory = directory
        self.inputs = inputs
        self.salt = salt
        self.outputs = outputs
        self.requires = requires
    }
}
