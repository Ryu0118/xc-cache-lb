import Foundation
import ProcessRunning
import Subprocess
import System

/// Runs the wrapped command through swift-subprocess: stdin inherited, output streamed in chunks, signals forwarded.
package struct SubprocessChildRunner: ChildProcessRunning {
    private let processes: any ProcessRunning

    /// Creates a runner over `processes`.
    package init(processes: some ProcessRunning) {
        self.processes = processes
    }

    /// Runs `child` and returns its exit status; 128 + n when signal n ended it.
    package func run(_ child: ChildProcess) async throws -> Int32 {
        guard let program = child.argv.first else {
            throw XcslotError(.internalError, "Cannot run an empty command")
        }
        do {
            let result = try await processes.run(
                .name(program),
                arguments: Arguments(Array(child.argv.dropFirst())),
                environment: .custom(SubprocessEnvironment.keyed(child.environment)),
                workingDirectory: FilePath(child.directory),
                platformOptions: PlatformOptions(),
                input: .currentStandardInput,
                output: .sequence,
                error: .sequence,
            ) { execution in
                let forwarding = SignalForwarding { number in
                    // The child may already be gone when the signal arrives; there is nothing left to stop.
                    try? execution.send(signal: Signal(rawValue: number))
                }
                defer { forwarding.stop() }
                try await Self.drain(execution.standardOutput, execution.standardError, child)
            }
            return ExitStatus.code(of: result.terminationStatus)
        } catch let error as SubprocessError {
            throw SubprocessFailure.make(program, error)
        }
    }

    private static func drain(
        _ output: SubprocessOutputSequence,
        _ error: SubprocessOutputSequence,
        _ child: ChildProcess,
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                for try await buffer in output {
                    child.onStandardOutput(buffer.withUnsafeBytes { Data($0) })
                }
            }
            group.addTask {
                for try await buffer in error {
                    child.onStandardError(buffer.withUnsafeBytes { Data($0) })
                }
            }
            try await group.waitForAll()
        }
    }
}
