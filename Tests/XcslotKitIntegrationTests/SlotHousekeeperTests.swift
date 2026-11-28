import XcslotTestSupport
import Foundation
@testable import XcslotKit
import Testing

@Suite("Housekeeping removes what is abandoned and never a held slot")
struct SlotHousekeeperTests {
    private let day = 24.0 * 60 * 60 * 1000

    private func makeSlot(_ scratch: Scratch, directory: String, main: String, number: Int, usedAt: Double) throws -> SlotPaths {
        let slot = SlotPaths(repositoryDirectory: directory, number: number)
        try FileManager.default.createDirectory(atPath: slot.source, withIntermediateDirectories: true)
        let states = SlotStateStore(fileManager: FileManager.default)
        try states.recordMainCheckout(main, in: directory)
        var state = SlotState()
        state.usedAt = usedAt
        try states.write(state, at: slot.state)
        return slot
    }

    private func housekeeper(_ scratch: Scratch, pid: Int32, alive: [Int32: String], clock: ManualClock) -> SlotHousekeeper {
        let table = StaticProcessTable(alive: alive)
        let lock = DirectoryLock(fileManager: FileManager.default, processes: table, clock: clock, pid: pid)
        return SlotHousekeeper(fileManager: FileManager.default, lock: lock, git: scratch.git, clock: clock)
    }

    @Test("slots of deleted repositories and idle extra slots go, a held one stays, and the pass runs once a day")
    func sweeps() async throws {
        let scratch = try Scratch()
        let root = scratch.path.appending("slots")
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        let clock = ManualClock(now: Date().timeIntervalSince1970 * 1000)
        let alive: [Int32: String] = [1: "a", 2: "b"]
        let keeper = housekeeper(scratch, pid: 1, alive: alive, clock: clock)
        let live = root.appending("app-11111111")
        let gone = root.appending("old-22222222")
        _ = try makeSlot(scratch, directory: live, main: repo, number: 1, usedAt: clock.now() - 3 * day)
        let expired = try makeSlot(scratch, directory: live, main: repo, number: 4, usedAt: clock.now() - 2 * day)
        let recent = try makeSlot(scratch, directory: live, main: repo, number: 5, usedAt: clock.now() - 1000)
        let held = try makeSlot(scratch, directory: live, main: repo, number: 6, usedAt: clock.now() - 2 * day)
        let holder = DirectoryLock(fileManager: FileManager.default, processes: StaticProcessTable(alive: alive), clock: clock, pid: 2)
        #expect(holder.tryLock(held.lock, label: "building"))
        _ = try makeSlot(scratch, directory: gone, main: scratch.path.appending("deleted-repo"), number: 1, usedAt: clock.now())

        let swept = await keeper.sweep(root: root, configuredSlots: 3)
        #expect(FileManager.default.fileExists(atPath: SlotPaths(repositoryDirectory: live, number: 1).directory))
        #expect(!FileManager.default.fileExists(atPath: expired.directory))
        #expect(FileManager.default.fileExists(atPath: recent.directory))
        #expect(FileManager.default.fileExists(atPath: held.directory))
        #expect(!FileManager.default.fileExists(atPath: gone))
        #expect(swept == SweepResult(orphanedRepos: [gone], expiredSlots: [expired.directory]))

        let late = try makeSlot(scratch, directory: live, main: repo, number: 7, usedAt: clock.now() - 2 * day)
        _ = await keeper.sweep(root: root, configuredSlots: 3)
        #expect(FileManager.default.fileExists(atPath: late.directory))
        clock.advance(day + 1)
        _ = await keeper.sweep(root: root, configuredSlots: 3)
        #expect(!FileManager.default.fileExists(atPath: late.directory))

        #expect(await keeper.remove(held, main: repo) == false)
    }

    @Test("only the newest logs are kept")
    func rotatesLogs() throws {
        let scratch = try Scratch()
        let logs = scratch.path.appending("logs")
        try FileManager.default.createDirectory(atPath: logs, withIntermediateDirectories: true)
        for day in 10 ..< 25 {
            FileManager.default.createFile(atPath: logs.appending("2026-01-\(day).log"), contents: Data("x".utf8))
        }
        let clock = ManualClock(now: 0)
        let lock = DirectoryLock(fileManager: FileManager.default, processes: StaticProcessTable(alive: [:]), clock: clock, pid: 1)
        let keeper = SlotHousekeeper(fileManager: FileManager.default, lock: lock, git: Git(tools: scratch.tools), clock: clock)
        keeper.rotateLogs(in: scratch.path, keep: 10)
        let kept = try FileManager.default.contentsOfDirectory(atPath: logs).sorted()
        #expect(kept.count == 10)
        #expect(kept.first == "2026-01-15.log")
    }
}
