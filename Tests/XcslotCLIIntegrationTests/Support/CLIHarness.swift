import FileManagerProtocol
import Foundation
import ProcessRunning
import Synchronization
@testable import XcslotCLI
@testable import XcslotKit
import XcslotTestSupport

/// What one in-process run of the CLI printed and returned.
struct CLIResult {
    let code: Int32
    let stdout: String
    let stderr: String

    /// The last stdout line parsed as JSON.
    var json: [String: Any] {
        let line = stdout.split(separator: "\n").last.map(String.init) ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]) ?? [:]
    }

    /// The last stderr line parsed as JSON.
    var errorJSON: [String: Any] {
        let line = stderr.split(separator: "\n").last.map(String.init) ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]) ?? [:]
    }

    var error: [String: Any]? {
        errorJSON["error"] as? [String: Any]
    }

    var data: [String: Any]? {
        json["data"] as? [String: Any]
    }
}

/// A private slots root and config, real git and real child processes, and the CLI run in-process against them.
final class CLIHarness: Sendable {
    let scratch: Scratch
    let home: String

    init() throws {
        scratch = try Scratch()
        home = scratch.path.appending("home")
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    }

    /// Runs `xcslot <arguments>` from `directory`.
    func run(_ arguments: [String], in directory: String, environment extra: [String: String] = [:]) async -> CLIResult {
        let stdout = Mutex(Data())
        let stderr = Mutex(Data())
        let output = CLIOutput(
            standardOutput: { chunk in stdout.withLock { $0.append(chunk) } },
            standardError: { chunk in stderr.withLock { $0.append(chunk) } },
            standardOutputIsTerminal: false,
        )
        var variables = [
            "PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin",
            "HOME": home,
            "XCSLOT_HOME": home.appending("slots"),
            "XCSLOT_CONFIG": home.appending("config.json"),
        ]
        variables.merge(extra) { _, new in new }
        let environment = HostEnvironment(
            variables: variables, currentDirectory: directory, home: home, pid: ProcessInfo.processInfo.processIdentifier,
        )
        let processes = ProcessRunner()
        let tools = SubprocessToolRunner(processes: processes, environment: variables)
        let context = CLIContext(
            output: output,
            dependencies: SlotDependencies(
                fileManager: FileManager.default, git: Git(tools: tools), tools: tools,
                children: SubprocessChildRunner(processes: processes), processes: SysctlProcessTable(),
                clock: SystemClock(), reporter: CLIProgress(output: output), output: output, environment: environment,
            ),
        )
        let code = await XcslotEntryPoint.run(arguments: arguments, context: context)
        return CLIResult(
            code: code,
            stdout: String(decoding: stdout.withLock { $0 }, as: UTF8.self),
            stderr: String(decoding: stderr.withLock { $0 }, as: UTF8.self),
        )
    }

    /// Writes an executable script into a fresh folder and returns a PATH that finds it first.
    func pathWithScripts(_ scripts: [String: String]) throws -> String {
        let bin = scratch.path.appending("bin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        for (name, body) in scripts {
            let path = bin.appending(name)
            FileManager.default.createFile(atPath: path, contents: Data(body.utf8))
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
        return bin + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")
    }
}
