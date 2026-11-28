import CacheLBKit
import FileManagerProtocol
import Foundation
import ProcessRunning
import XcslotCLI
import XcslotKit

/// Everything a command takes from the outside world. The live value is the only place xc-cache-lb reads
/// `ProcessInfo`; tests pass their own.
package struct CacheLBContext: Sendable {
    /// Where the commands write.
    package var output: CLIOutput
    /// What the Kit's Runners work with.
    package var dependencies: SlotDependencies
    /// The volume's free space.
    package var space: any FreeSpaceReading
    /// How candidates are copied.
    package var cloner: any Cloning

    package init(output: CLIOutput, dependencies: SlotDependencies, space: some FreeSpaceReading, cloner: some Cloning) {
        self.output = output
        self.dependencies = dependencies
        self.space = space
        self.cloner = cloner
    }

    /// The settings of this run.
    package func settings() throws -> CacheLBSettings {
        try CacheLBSettings.read(dependencies.environment, fileManager: dependencies.fileManager)
    }

    /// The real process: its streams, environment, file system, children and clock.
    package static var live: CacheLBContext {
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
        return CacheLBContext(
            output: output,
            dependencies: SlotDependencies(
                fileManager: FileManager.default,
                git: Git(tools: tools),
                tools: tools,
                children: SubprocessChildRunner(processes: processes),
                processes: SysctlProcessTable(),
                clock: SystemClock(),
                reporter: CacheLBProgress(output: output),
                output: output,
                environment: environment,
            ),
            space: StatfsFreeSpace(),
            cloner: ApfsCloner(fileManager: FileManager.default),
        )
    }
}
