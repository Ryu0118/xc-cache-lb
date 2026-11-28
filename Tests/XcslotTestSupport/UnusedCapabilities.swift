import XcslotKit

/// A tool runner that must never be called; a test that reaches it has found an unexpected side effect.
package struct UnusedTools: ToolRunning {
    package init() {}

    package func run(_ argv: [String], in directory: String?) async throws -> ToolResult {
        throw XcslotError(.internalError, "unexpected tool call: \(argv.joined(separator: " "))")
    }
}

/// A child runner that must never be called.
package struct UnusedChildren: ChildProcessRunning {
    package init() {}

    package func run(_ child: ChildProcess) async throws -> Int32 {
        throw XcslotError(.internalError, "unexpected child process: \(child.argv.joined(separator: " "))")
    }
}
