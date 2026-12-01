/// What a short helper command printed and how it ended.
package struct ToolResult: Equatable, Sendable {
    /// The exit status.
    package let code: Int32
    /// Everything it wrote to stdout.
    package let standardOutput: String
    /// Everything it wrote to stderr.
    package let standardError: String

    package init(code: Int32, standardOutput: String = "", standardError: String = "") {
        self.code = code
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

/// Runs a short helper command (`du`, `cp`, `dsymutil`) to completion.
package protocol ToolRunning: Sendable {
    /// Runs `argv` in `directory` (or the current one). A missing executable throws `tool_missing`.
    func run(_ argv: [String], in directory: String?) async throws -> ToolResult
}
