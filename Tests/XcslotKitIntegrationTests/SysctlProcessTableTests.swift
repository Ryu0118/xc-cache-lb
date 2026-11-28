import Foundation
import ProcessRunning
import Subprocess
import Testing
@testable import XcslotKit
import XcslotTestSupport

@Suite("The kernel's start time matches what ps prints, in every time zone")
struct SysctlProcessTableTests {
    @Test("this process's start time equals ps -o lstart= under TZ=UTC LC_ALL=C, whitespace collapsed")
    func matchesPs() async throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let result = try await ProcessRunner().run(
            .name("ps"),
            arguments: ["-o", "lstart=", "-p", String(pid)],
            environment: .custom(["TZ": "UTC", "LC_ALL": "C"]),
            output: .string(limit: 4096),
        )
        let printed = try #require(result.standardOutput)
        let collapsed = printed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(SysctlProcessTable().startOf(pid: pid) == collapsed)
    }

    @Test("a pid that does not exist has no start time")
    func missingProcess() {
        #expect(SysctlProcessTable().startOf(pid: 2_000_000_000) == nil)
    }
}
