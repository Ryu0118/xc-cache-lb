import Foundation
import ProcessRunning
import Subprocess
import System

/// What one run of the real `xcslot` binary printed and returned.
struct BinaryResult {
    let code: Int32
    let stdout: String
    let stderr: String
}

/// The compiled `xcslot` under test, run as a child process the way an agent runs it.
struct XcslotBinary {
    /// The package root, three folders above this file's package.
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    let home: String

    /// `XCSLOT_BIN`, or the debug build of this repository.
    static var path: String {
        ProcessInfo.processInfo.environment["XCSLOT_BIN"] ?? root.appending(path: ".build/debug/xcslot").path(percentEncoded: false)
    }

    /// Runs `xcslot <arguments>` in `directory` with a private slots root and config.
    func run(_ arguments: [String], in directory: String, environment extra: [String: String] = [:]) async throws -> BinaryResult {
        var variables = [
            "PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin",
            "HOME": home,
            "XCSLOT_HOME": home + "/slots",
            "XCSLOT_CONFIG": home + "/config.json",
        ]
        variables.merge(extra) { _, new in new }
        let keyed = Dictionary(uniqueKeysWithValues: variables.map { (Environment.Key(rawValue: $0.key)!, $0.value) })
        let result = try await ProcessRunner().run(
            .path(FilePath(Self.path)),
            arguments: Arguments(arguments),
            environment: .custom(keyed),
            workingDirectory: FilePath(directory),
            platformOptions: PlatformOptions(),
            input: .none,
            output: .string(limit: 1 << 28),
            error: .string(limit: 1 << 26),
        )
        let code: Int32 = switch result.terminationStatus {
        case let .exited(code): code
        case let .signaled(signal): 128 + signal
        }
        return BinaryResult(code: code, stdout: result.standardOutput, stderr: result.standardError)
    }
}
