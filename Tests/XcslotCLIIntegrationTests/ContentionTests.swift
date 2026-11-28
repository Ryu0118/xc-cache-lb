import Foundation
import XcslotTestSupport
import Testing

@Suite("Builds that wait for a slot or a permit, and the failures that say who holds them")
struct ContentionTests {
    private let harness: CLIHarness

    init() throws {
        harness = try CLIHarness()
    }

    @Test("when every slot is busy the command says who holds them and fails with slots_busy")
    func slotsBusy() async throws {
        let repo = try await harness.scratch.makeRepo(["A.swift": "a"])
        try harness.scratch.write(harness.home, ["config.json": #"{"slots":1}"#])
        let first = try await harness.scratch.addWorktree(repo, "one")
        let second = try await harness.scratch.addWorktree(repo, "two")
        let holder = Task { await harness.run(["run", "--", "sleep", "3"], in: first) }
        try await Task.sleep(for: .milliseconds(1200))

        let blocked = await harness.run(["run", "--no-wait", "--", "true"], in: second)
        #expect(blocked.code == 110)
        #expect(blocked.error?["code"] as? String == "slots_busy")
        let next = (blocked.error?["next"] as? [[String: Any]])?.first?["command"] as? String
        #expect(next == "xcslot status")
        let details = String(describing: blocked.error?["details"] ?? "")
        #expect(details.contains("sleep 3"))

        let status = await harness.run(["status"], in: harness.home)
        let statusText = String(describing: status.data ?? [:])
        #expect(statusText.contains("sleep 3"))
        #expect(await holder.value.code == 0)
    }

    @Test("a build past maxConcurrent waits for a permit, unless --slots asks for that many at once")
    func permitCap() async throws {
        let repo = try await harness.scratch.makeRepo(["A.swift": "a"])
        try harness.scratch.write(harness.home, ["config.json": #"{"slots":2,"maxConcurrent":1}"#])
        let one = try await harness.scratch.addWorktree(repo, "one")
        let holder = Task { await harness.run(["run", "--", "sleep", "3"], in: one) }
        try await Task.sleep(for: .milliseconds(1200))

        let capped = await harness.run(["run", "--no-wait", "--", "true"], in: try await harness.scratch.addWorktree(repo, "two"))
        #expect(capped.code == 110)
        #expect((capped.error?["message"] as? String)?.contains("maxConcurrent: 1") == true)
        let asked = await harness.run(["run", "--no-wait", "--slots", "2", "--", "true"], in: try await harness.scratch.addWorktree(repo, "three"))
        #expect(asked.code == 0)
        #expect(await holder.value.code == 0)
    }
}
