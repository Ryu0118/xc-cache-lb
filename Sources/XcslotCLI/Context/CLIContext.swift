import FileManagerProtocol
import Foundation
import ProcessRunning
import XcslotKit

/// Everything a command takes from the outside world. The live value is the only place the CLI reads `ProcessInfo`;
/// tests pass their own.
package struct CLIContext: Sendable {
    /// Where the commands write.
    package var output: CLIOutput
    /// What the Kit's Runners work with.
    package var dependencies: SlotDependencies

    package init(output: CLIOutput, dependencies: SlotDependencies) {
        self.output = output
        self.dependencies = dependencies
    }

    /// The real process: its streams, environment, file system, children and clock.
    package static var live: CLIContext {
        let output = CLIOutput.live
        let variables = ProcessInfo.processInfo.environment
        let environment = HostEnvironment(
            variables: variables,
            currentDirectory: FileManager.default.currentDirectoryPath,
            home: NSHomeDirectory(),
            pid: ProcessInfo.processInfo.processIdentifier,
        )
        let processes = ProcessRunner()
        let tools = SubprocessToolRunner(processes: processes, environment: variables)
        return CLIContext(
            output: output,
            dependencies: SlotDependencies(
                fileManager: FileManager.default,
                git: Git(tools: tools),
                tools: tools,
                children: SubprocessChildRunner(processes: processes),
                processes: SysctlProcessTable(),
                clock: SystemClock(),
                reporter: CLIProgress(output: output),
                output: output,
                environment: environment,
            ),
        )
    }
}
