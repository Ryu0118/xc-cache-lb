import XcslotTestSupport
import FileManagerProtocol
import Foundation
@testable import XcslotKit
import Synchronization
import Testing

@Suite("Folder locks: one holder, reclaimed only from a dead owner")
struct DirectoryLockTests {
    private func lock(pid: Int32, _ processes: some ProcessTable, clock: some Clocking = FakeClock()) -> DirectoryLock {
        DirectoryLock(fileManager: FileManager.default, processes: processes, clock: clock, pid: pid)
    }

    @Test("a lock has one holder, only its owner releases it, and it is reclaimed when the owner is gone")
    func oneHolder() throws {
        let scratch = try TemporaryDirectory()
        let dir = scratch.path.appending("lock")
        let processes = FakeProcessTable(alive: [10: "Mon 1", 20: "Mon 2"])
        let first = lock(pid: 10, processes)
        let second = lock(pid: 20, processes)
        #expect(first.tryLock(dir, label: "build A"))
        #expect(!second.tryLock(dir, label: "build B"))
        #expect(second.holder(of: dir)?.label == "build A")
        second.unlock(dir)
        #expect(second.holder(of: dir)?.pid == 10)

        processes.kill(10)
        #expect(second.holder(of: dir) == nil)
        #expect(second.tryLock(dir, label: "build B"))
        #expect(first.holder(of: dir)?.label == "build B")
    }

    @Test("a reused pid with another start time does not keep a dead owner's lock")
    func reusedPid() throws {
        let scratch = try TemporaryDirectory()
        let dir = scratch.path.appending("lock")
        #expect(lock(pid: 10, FakeProcessTable(alive: [10: "Mon 1"])).tryLock(dir, label: "old"))
        let later = FakeProcessTable(alive: [10: "Tue 9", 20: "Tue 9"])
        #expect(lock(pid: 20, later).tryLock(dir, label: "new"))
    }

    @Test("a lock written without startedUtc is compared on its started field")
    func legacyOwner() throws {
        let scratch = try TemporaryDirectory()
        let dir = scratch.path.appending("lock")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try scratch.write(["lock/owner.json": #"{"pid":10,"started":"Mon 1","label":"old","since":1}"#])
        let processes = FakeProcessTable(alive: [10: "Mon 1", 20: "Mon 2"])
        #expect(lock(pid: 20, processes).holder(of: dir)?.label == "old")
        #expect(!lock(pid: 20, processes).tryLock(dir, label: "new"))
    }

    @Test("two callers taking over the same dead lock end with one holder")
    func racingTakeover() throws {
        let scratch = try TemporaryDirectory()
        let dir = scratch.path.appending("lock")
        #expect(lock(pid: 10, FakeProcessTable(alive: [10: "Mon 1"])).tryLock(dir, label: "dead"))
        let other = lock(pid: 30, FakeProcessTable(alive: [20: "Mon 2", 30: "Mon 3"]))
        let interleaved = Mutex(false)
        let aGot = Mutex(false)
        // B's first look at the dead owner lets A take the lock over in between.
        let b = FakeProcessTable(alive: [20: "Mon 2", 30: "Mon 3"]) { pid in
            let first = interleaved.withLock { value -> Bool in
                defer { value = true }
                return pid == 10 && !value
            }
            if first {
                aGot.withLock { $0 = other.tryLock(dir, label: "A") }
            }
        }
        let bGot = lock(pid: 20, b).tryLock(dir, label: "B")
        #expect(aGot.withLock { $0 })
        #expect(!bGot)
        #expect(other.holder(of: dir)?.label == "A")
    }

    @Test("a breaker owns its guard while it checks the dead lock, and removes it afterwards")
    func breakerOwnsGuard() throws {
        let scratch = try TemporaryDirectory()
        let dir = scratch.path.appending("lock")
        #expect(lock(pid: 10, FakeProcessTable(alive: [10: "Mon 1"])).tryLock(dir, label: "dead"))
        let guardOwner = Mutex<Int32?>(nil)
        let b = FakeProcessTable(alive: [20: "Mon 2", 30: "Mon 3"]) { pid in
            guard pid == 10, let data = FileManager.default.contents(atPath: "\(dir).breaking/owner.json") else {
                return
            }
            guardOwner.withLock { $0 = (try? JSONDecoder().decode(LockOwner.self, from: data))?.pid }
        }
        #expect(lock(pid: 20, b).tryLock(dir, label: "B"))
        #expect(guardOwner.withLock { $0 } == 20)
        #expect(!FileManager.default.fileExists(atPath: "\(dir).breaking"))
    }

    @Test("a lock folder without an owner is taken over only after the grace period")
    func ownerlessGrace() throws {
        let scratch = try TemporaryDirectory()
        let dir = scratch.path.appending("lock")
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let clock = FakeClock(now: Date().timeIntervalSince1970 * 1000)
        let me = lock(pid: 20, FakeProcessTable(alive: [20: "Mon 2"]), clock: clock)
        #expect(!me.tryLock(dir, label: "new"))
        clock.advance(11000)
        #expect(me.tryLock(dir, label: "new"))
    }

    @Test("permits cap how many commands run at once")
    func permits() throws {
        let scratch = try TemporaryDirectory()
        let permits = scratch.path.appending("permits")
        let processes = FakeProcessTable(alive: [1: "a", 2: "b", 3: "c"])
        let one = try #require(try lock(pid: 1, processes).tryPermit(in: permits, max: 2, label: "one"))
        #expect(try lock(pid: 2, processes).tryPermit(in: permits, max: 2, label: "two") != nil)
        #expect(try lock(pid: 3, processes).tryPermit(in: permits, max: 2, label: "three") == nil)
        lock(pid: 1, processes).unlock(one)
        #expect(try lock(pid: 3, processes).tryPermit(in: permits, max: 2, label: "three") != nil)
    }
}
