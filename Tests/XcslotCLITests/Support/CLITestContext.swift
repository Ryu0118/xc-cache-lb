import Foundation
@testable import XcslotCLI
@testable import XcslotKit
import XcslotTestSupport

/// A context whose every side effect is a fake, so a command can be tested without a repository or a process.
enum CLITestContext {
    static func make(output: RecordingOutput, home: String, isTerminal: Bool = false) -> CLIContext {
        let cli = output.output(isTerminal: isTerminal)
        return CLIContext(
            output: cli,
            dependencies: SlotDependencies(
                fileManager: FileManager.default,
                git: FakeGit(),
                tools: UnusedTools(),
                children: UnusedChildren(),
                processes: StaticProcessTable(alive: [:]),
                clock: FakeClock(),
                reporter: CLIProgress(output: cli),
                output: cli,
                environment: HostEnvironment(variables: ["XCSLOT_HOME": home.appending("slots")], currentDirectory: home, home: home, pid: 1),
            ),
        )
    }
}
