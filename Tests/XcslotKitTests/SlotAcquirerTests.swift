import FileManagerProtocol
import Foundation
import Synchronization
import Testing
@testable import XcslotKit
import XcslotTestSupport

@Suite("Waiting in line for a slot and for a build permit")
struct SlotAcquirerTests {
    private func acquirer(
        pid: Int32,
        table: FakeProcessTable,
        clock: FakeClock,
        reporter: RecordingReporter = RecordingReporter(),
        git: FakeGit = FakeGit(),
    ) -> SlotAcquirer {
        let lock = DirectoryLock(fileManager: FileManager.default, processes: table, clock: clock, pid: pid)
        return SlotAcquirer(git: git, fileManager: FileManager.default, lock: lock, clock: clock, reporter: reporter)
    }

    private func repository(_ scratch: TemporaryDirectory) -> Repository {
        Repository(worktree: "/w/app", main: "/w/app", directory: scratch.path.appending("repo"))
    }

    @Test("a free slot is taken, preferring the slot this worktree used last")
    func prefersOwnSlot() async throws {
        let scratch = try TemporaryDirectory()
        let repo = repository(scratch)
        let states = SlotStateStore(fileManager: FileManager.default)
        var state = SlotState()
        state.source = "/w/app"
        state.head = "old"
        try states.write(state, at: SlotPaths(repositoryDirectory: repo.directory, number: 2).state)

        let clock = FakeClock()
        let taker = acquirer(pid: 1, table: FakeProcessTable(alive: [1: "a"]), clock: clock)
        let slot = try await taker.acquireSlot(
            repository: repo, head: "new", count: 3, label: "build",
            wait: WaitPolicy(milliseconds: 0, startedAt: clock.now()),
        )
        #expect(slot.number == 2)
    }

    @Test("with every slot held and no wait, the command fails with slots_busy naming the holders and pointing at status")
    func busyWithoutWaiting() async throws {
        let scratch = try TemporaryDirectory()
        let repo = repository(scratch)
        let table = FakeProcessTable(alive: [1: "a", 2: "b"])
        let clock = FakeClock()
        let holder = acquirer(pid: 1, table: table, clock: clock)
        _ = try await holder.acquireSlot(repository: repo, head: "h", count: 1, label: "sleep 3 (/w/one)", wait: WaitPolicy(milliseconds: 0, startedAt: clock.now()))

        let error = await #expect(throws: XcslotError.self) {
            try await acquirer(pid: 2, table: table, clock: clock).acquireSlot(
                repository: repo, head: "h", count: 1, label: "true",
                wait: WaitPolicy(milliseconds: 0, startedAt: clock.now()),
            )
        }
        #expect(error?.code == .slotsBusy)
        #expect(error?.next.first?.command == "xcslot status")
        let details = String(describing: error?.details)
        #expect(details.contains("sleep 3"))
    }

    @Test("a waiting command says who holds the slot once, then takes it when the holder is gone")
    func waitsThenTakes() async throws {
        let scratch = try TemporaryDirectory()
        let repo = repository(scratch)
        let table = FakeProcessTable(alive: [1: "a", 2: "b"])
        let startClock = FakeClock()
        _ = try await acquirer(pid: 1, table: table, clock: startClock).acquireSlot(
            repository: repo, head: "h", count: 1, label: "holder", wait: WaitPolicy(milliseconds: 0, startedAt: startClock.now()),
        )
        let sleeps = Mutex(0)
        let clock = FakeClock(now: startClock.now()) {
            if sleeps.withLock({ value -> Bool in value += 1; return value == 3 }) {
                table.kill(1)
            }
        }
        let reporter = RecordingReporter()
        let slot = try await acquirer(pid: 2, table: table, clock: clock, reporter: reporter).acquireSlot(
            repository: repo, head: "h", count: 1, label: "waiter", wait: WaitPolicy(milliseconds: 3_600_000, startedAt: clock.now()),
        )
        #expect(slot.number == 1)
        #expect(reporter.lines.count == 1)
        #expect(reporter.lines.first?.hasPrefix("waiting for a build slot:") == true)
        #expect(reporter.lines.first?.contains("holder") == true)
    }

    @Test("a build past maxConcurrent waits for a permit, and the failure names the cap")
    func permitCap() async throws {
        let scratch = try TemporaryDirectory()
        let table = FakeProcessTable(alive: [1: "a", 2: "b"])
        let clock = FakeClock()
        let wait = WaitPolicy(milliseconds: 0, startedAt: clock.now())
        _ = try await acquirer(pid: 1, table: table, clock: clock).acquirePermit(root: scratch.path, max: 1, label: "one", wait: wait)
        let error = await #expect(throws: XcslotError.self) {
            try await acquirer(pid: 2, table: table, clock: clock).acquirePermit(root: scratch.path, max: 1, label: "two", wait: wait)
        }
        #expect(error?.code == .slotsBusy)
        #expect(error?.message.contains("maxConcurrent: 1") == true)
        #expect(try await acquirer(pid: 2, table: table, clock: clock).acquirePermit(root: scratch.path, max: 2, label: "two", wait: wait).hasSuffix("permit-2"))
    }
}
