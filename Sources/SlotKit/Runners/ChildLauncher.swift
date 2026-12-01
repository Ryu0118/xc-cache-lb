import Foundation

/// Runs the wrapped command with its output streamed through: slot paths mapped back to the worktree, a full log kept,
/// and the environment made the same for every worktree and agent session.
struct ChildLauncher: Sendable {
    /// Where a child's stdout goes. A preparation step's goes to stderr so stdout stays the wrapped command's.
    enum StandardOutputTarget {
        case standardOutput, standardError
    }

    struct Launch: Sendable {
        let argv: [String]
        let directory: String
        var environment: [String: String] = [:]
        var mapper: PathMapper?
        var logPath: String?
        var standardOutputTo = StandardOutputTarget.standardOutput
    }

    let dependencies: SlotDependencies

    /// Runs `launch` and returns its exit status.
    func run(_ launch: Launch) async throws -> Int32 {
        let output = dependencies.output
        let log = launch.logPath.map { RunLog(path: $0, fileManager: dependencies.fileManager) }
        let toStandardOutput = launch.standardOutputTo == .standardOutput
        let standardOutput = LineForwarder(mapper: launch.mapper) { chunk in
            if toStandardOutput {
                output.writeStandardOutput(chunk)
            } else {
                output.writeStandardError(chunk)
            }
            log?.append(chunk)
        }
        let standardError = LineForwarder(mapper: launch.mapper) { chunk in
            output.writeStandardError(chunk)
            log?.append(chunk)
        }
        defer { log?.close() }
        let merged = dependencies.environment.variables.merging(launch.environment) { _, override in override }
        let child = ChildProcess(
            argv: launch.argv,
            directory: launch.directory,
            environment: ChildEnvironment.forSlotCommand(merged, directory: launch.directory),
            onStandardOutput: { standardOutput.feed($0) },
            onStandardError: { standardError.feed($0) },
        )
        let code = try await dependencies.children.run(child)
        standardOutput.finish()
        standardError.finish()
        return code
    }
}
