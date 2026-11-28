/// Where the caller is and where the slot is, as an argument rewrite needs them.
package struct ArgumentPlaces: Equatable, Sendable {
    /// Where the caller ran the command.
    package let currentDirectory: String
    /// The caller's worktree.
    package let worktree: String
    /// The slot's mirrored checkout.
    package let slotSource: String
    /// The slot's DerivedData.
    package let slotDerivedData: String

    package init(currentDirectory: String, worktree: String, slotSource: String, slotDerivedData: String) {
        self.currentDirectory = currentDirectory
        self.worktree = worktree
        self.slotSource = slotSource
        self.slotDerivedData = slotDerivedData
    }
}

/// Product folders a build setting placed in the worktree: built in the slot, cloned back after.
package struct ProductHandOut: Equatable, Sendable {
    /// The folder the build wrote in the slot.
    package let built: String
    /// The folder the caller asked for.
    package let destination: String

    package init(built: String, destination: String) {
        self.built = built
        self.destination = destination
    }
}

/// An xcodebuild command line pointed at a slot.
package struct RewrittenArguments: Equatable, Sendable {
    /// The arguments to run.
    package let arguments: [String]
    /// The slot directory that mirrors the caller's directory.
    package let directory: String
    /// The DerivedData the caller asked for; the built products are handed out under it.
    package let derivedDataAsked: String?
    /// Product folders to clone back after the build.
    package let handOut: [ProductHandOut]
}
