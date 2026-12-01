import Foundation

/// A command to run with its output streamed through.
package struct ChildProcess: Sendable {
    /// The program and its arguments.
    package let argv: [String]
    /// The directory it runs in.
    package let directory: String
    /// Its whole environment; nothing is inherited.
    package let environment: [String: String]
    /// Receives stdout chunks as they arrive.
    package let onStandardOutput: @Sendable (Data) -> Void
    /// Receives stderr chunks as they arrive.
    package let onStandardError: @Sendable (Data) -> Void

    package init(
        argv: [String],
        directory: String,
        environment: [String: String],
        onStandardOutput: @escaping @Sendable (Data) -> Void,
        onStandardError: @escaping @Sendable (Data) -> Void,
    ) {
        self.argv = argv
        self.directory = directory
        self.environment = environment
        self.onStandardOutput = onStandardOutput
        self.onStandardError = onStandardError
    }
}

/// Runs the wrapped command with stdin inherited and its output streamed.
package protocol ChildProcessRunning: Sendable {
    /// Returns the exit status, 128 + n when signal n ended it. A missing executable throws `tool_missing`.
    func run(_ child: ChildProcess) async throws -> Int32
}
