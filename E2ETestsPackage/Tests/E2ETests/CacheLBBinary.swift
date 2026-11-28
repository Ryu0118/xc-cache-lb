import Foundation
import ProcessRunning
import Subprocess
import System

/// The compiled `xc-cache-lb` under test, run as a child process the way an agent runs it.
struct CacheLBBinary {
    let home: String

    /// `XC_CACHE_LB_BIN`, or the debug build of this repository.
    static var path: String {
        ProcessInfo.processInfo.environment["XC_CACHE_LB_BIN"] ?? XcslotBinary.root.appending(path: ".build/debug/xc-cache-lb").path(percentEncoded: false)
    }

    /// Runs `xc-cache-lb <arguments>` in `directory` with a private root.
    func run(_ arguments: [String], in directory: String) async throws -> BinaryResult {
        let variables = [
            "PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin",
            "HOME": home,
            "XC_CACHE_LB_HOME": home + "/lb",
            "XC_CACHE_LB_MIN_FREE_GB": "0",
        ]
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
