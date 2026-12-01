/// One `xcslot xcodebuild …` or `xcslot run -- …` invocation, as the command parsed it.
package struct SlotRunRequest: Equatable, Sendable {
    /// What is wrapped: xcodebuild itself, or any other build command.
    package enum Wrapped: String, Sendable {
        case xcodebuild
        case run
    }

    /// How long to wait for a free slot.
    package enum Wait: Equatable, Sendable {
        /// Fail at once when no slot is free.
        case never
        /// Wait this many seconds.
        case seconds(Int)
    }

    /// What is wrapped.
    package let wrapped: Wrapped
    /// The wrapped command's own arguments, untouched.
    package let arguments: [String]
    /// The worktree to build, instead of the current directory.
    package let from: String?
    /// How long to wait, or nil for the config's default.
    package let wait: Wait?
    /// Use up to this many slots for this run, and let as many builds run at once.
    package let slots: Int?
    /// Clone the built products here, with debug symbols.
    package let productsTo: String?
    /// Whether handed-out products get debug symbols.
    package let dsym: Bool

    package init(
        wrapped: Wrapped,
        arguments: [String],
        from: String? = nil,
        wait: Wait? = nil,
        slots: Int? = nil,
        productsTo: String? = nil,
        dsym: Bool = true,
    ) {
        self.wrapped = wrapped
        self.arguments = arguments
        self.from = from
        self.wait = wait
        self.slots = slots
        self.productsTo = productsTo
        self.dsym = dsym
    }

    /// The command that runs: `xcodebuild` plus its arguments, or the arguments themselves.
    package var command: [String] {
        wrapped == .xcodebuild ? ["xcodebuild"] + arguments : arguments
    }
}
