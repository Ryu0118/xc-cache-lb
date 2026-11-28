import Foundation
import ProcessRunning
import Synchronization
import Testing
@testable import XcslotKit
import XcslotTestSupport

@Suite("Running the wrapped command for real: streaming, exit status and environment")
struct SubprocessChildRunnerTests {
    private func run(_ script: String, environment: [String: String] = ["PATH": "/usr/bin:/bin"]) async throws -> (code: Int32, out: String, err: String) {
        let out = Mutex(Data())
        let err = Mutex(Data())
        let child = ChildProcess(
            argv: ["sh", "-c", script],
            directory: "/tmp",
            environment: environment,
            onStandardOutput: { chunk in out.withLock { $0.append(chunk) } },
            onStandardError: { chunk in err.withLock { $0.append(chunk) } },
        )
        let code = try await SubprocessChildRunner(processes: ProcessRunner()).run(child)
        return (code, String(decoding: out.withLock { $0 }, as: UTF8.self), String(decoding: err.withLock { $0 }, as: UTF8.self))
    }

    @Test("stdout and stderr are streamed apart and the exit code comes back")
    func streamsAndExits() async throws {
        let result = try await run("echo out; echo err >&2; exit 7")
        #expect(result.code == 7)
        #expect(result.out == "out\n")
        #expect(result.err == "err\n")
    }

    @Test("a command ended by a signal reports 128 plus the signal number")
    func signalExit() async throws {
        #expect(try await run("kill -TERM $$").code == 128 + 15)
    }

    @Test("the child sees exactly the environment it was given")
    func environment() async throws {
        let result = try await run("echo $KEEP-$DROP", environment: ["PATH": "/usr/bin:/bin", "KEEP": "yes"])
        #expect(result.out == "yes-\n")
    }

    @Test("a program that does not exist is tool_missing")
    func missingProgram() async throws {
        let child = ChildProcess(
            argv: ["definitely-not-a-program"],
            directory: "/tmp",
            environment: ["PATH": "/usr/bin:/bin"],
            onStandardOutput: { _ in },
            onStandardError: { _ in },
        )
        let error = await #expect(throws: XcslotError.self) {
            try await SubprocessChildRunner(processes: ProcessRunner()).run(child)
        }
        #expect(error?.code == .toolMissing)
    }

    @Test("a reader that closes early does not stop the command: a large output still finishes with its exit code")
    func largeOutput() async throws {
        let result = try await run("seq 1 200000; exit 3")
        #expect(result.code == 3)
        #expect(result.out.hasSuffix("200000\n"))
    }
}
