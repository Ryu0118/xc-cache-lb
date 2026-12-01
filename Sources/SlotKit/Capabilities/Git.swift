import Foundation

/// git, run through a tool runner in a given directory.
package struct Git: GitRunning {
    private let tools: any ToolRunning

    /// Creates a git client over `tools`.
    package init(tools: some ToolRunning) {
        self.tools = tools
    }

    /// Runs `git <arguments>` in `directory` and returns stdout.
    package func output(_ arguments: [String], in directory: String) async throws -> String {
        let result = try await tools.run(["git"] + arguments, in: directory)
        guard result.code == 0 else {
            throw XcslotError(
                .syncFailed,
                "git \(arguments.first ?? "") failed in \(directory): \(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))",
            )
        }
        return result.standardOutput
    }
}
