import ProcessRunning
import Subprocess
import System

/// Runs short helper commands through swift-subprocess, with git's repository variables removed.
package struct SubprocessToolRunner: ToolRunning {
    private static let outputLimit = 1 << 30

    private let processes: any ProcessRunning
    private let environment: [String: String]

    /// Creates a runner that inherits nothing but `environment`.
    package init(processes: some ProcessRunning, environment: [String: String]) {
        self.processes = processes
        self.environment = ChildEnvironment.withoutGitRepository(environment)
    }

    /// Runs `argv` to completion in `directory`.
    package func run(_ argv: [String], in directory: String?) async throws -> ToolResult {
        guard let program = argv.first else {
            throw XcslotError(.internalError, "Cannot run an empty command")
        }
        do {
            let result = try await processes.run(
                .name(program),
                arguments: Arguments(Array(argv.dropFirst())),
                environment: .custom(SubprocessEnvironment.keyed(environment)),
                workingDirectory: directory.map { FilePath($0) },
                platformOptions: PlatformOptions(),
                input: .none,
                output: .string(limit: Self.outputLimit),
                error: .string(limit: Self.outputLimit)
            )
            return ToolResult(
                code: ExitStatus.code(of: result.terminationStatus),
                standardOutput: result.standardOutput ?? "",
                standardError: result.standardError ?? ""
            )
        } catch let error as SubprocessError {
            throw SubprocessFailure.make(program, error)
        }
    }
}
