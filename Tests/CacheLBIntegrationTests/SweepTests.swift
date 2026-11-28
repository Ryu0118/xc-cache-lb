import Foundation
import Testing
import XcslotKit

@Suite("Removing build data nobody will use again")
struct SweepTests {
    private let harness: LBHarness

    init() throws {
        harness = try LBHarness()
    }

    private func sweep(from directory: String, environment: [String: String] = [:]) async -> LBResult {
        await harness.run(["prune", "--sweep", "--from", directory], in: directory, environment: environment)
    }

    @Test("a repository that no longer exists loses its slots, candidates and folder; one still there keeps its own")
    func goneRepositoryIsSwept() async throws {
        let gone = try await harness.makeRepo()
        _ = await harness.build(in: gone)
        let kept = try await harness.scratch.makeRepo(["Sources/Lib/F1.swift": "let a = 1\n"], name: "kept")
        _ = await harness.build(in: kept)
        #expect(try harness.repositoryFolders().count == 2)
        try FileManager.default.removeItem(atPath: gone)
        let result = await sweep(from: kept)
        #expect(result.code == 0)
        #expect((result.data?["sweptRepositories"] as? [String])?.count == 1)
        #expect(try harness.repositoryFolders().count == 1)
        #expect(try harness.candidateIDs().count == 1)
    }

    @Test("a slot a build holds is never swept, even in a repository that is gone")
    func liveLockBlocksTheSweep() async throws {
        let gone = try await harness.makeRepo()
        _ = await harness.build(in: gone)
        let kept = try await harness.scratch.makeRepo(["Sources/Lib/F1.swift": "let a = 1\n"], name: "kept")
        _ = await harness.build(in: kept)
        let folder = try harness.folder(ofRepositoryNamed: "app")
        let lock = DirectoryLock(fileManager: FileManager.default, processes: SysctlProcessTable(), clock: SystemClock(), pid: ProcessInfo.processInfo.processIdentifier)
        #expect(lock.tryLock(folder.appending("1", "lock"), label: "a running build"))
        try FileManager.default.removeItem(atPath: gone)
        _ = await sweep(from: kept)
        #expect(FileManager.default.fileExists(atPath: folder))
        lock.unlock(folder.appending("1", "lock"))
        _ = await sweep(from: kept)
        #expect(!FileManager.default.fileExists(atPath: folder))
    }

    @Test("a repository nothing built in for longer than it keeps loses everything, and git forgets its slots")
    func idleRepositoryIsSwept() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let folder = try harness.folder(ofRepositoryNamed: "app")
        try harness.ageEverything(in: folder)
        let other = try await harness.scratch.makeRepo(["Sources/Lib/F1.swift": "let a = 1\n"], name: "other")
        let result = await sweep(from: other, environment: ["XC_CACHE_LB_MAX_AGE_DAYS": "1"])
        #expect(result.code == 0)
        #expect(!FileManager.default.fileExists(atPath: folder))
        let worktrees = try await harness.scratch.sh(repo, "git", "worktree", "list")
        #expect(worktrees.split(separator: "\n").count == 1)
    }

    @Test("an idle slot of a repository in use is removed, and the slot in use stays")
    func idleSlotIsSwept() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let folder = try harness.repositoryFolder()
        try FileManager.default.createDirectory(atPath: folder.appending("2"), withIntermediateDirectories: true)
        try Data(#"{"usedAt":1}"#.utf8).write(to: URL(filePath: folder.appending("2", "state.json")))
        let result = await sweep(from: repo, environment: ["XC_CACHE_LB_MAX_AGE_DAYS": "1"])
        #expect((result.data?["sweptSlots"] as? [String])?.count == 1)
        #expect(!FileManager.default.fileExists(atPath: folder.appending("2")))
        #expect(FileManager.default.fileExists(atPath: folder.appending("1", "src")))
    }

    @Test("a slot that has never recorded a use is not idle, because a build may be setting it up this moment")
    func slotWithoutARecordedUseIsKept() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let folder = try harness.repositoryFolder()
        try FileManager.default.createDirectory(atPath: folder.appending("2"), withIntermediateDirectories: true)
        let result = await sweep(from: repo, environment: ["XC_CACHE_LB_MAX_AGE_DAYS": "1"])
        #expect((result.data?["sweptSlots"] as? [String]) == [])
        #expect(FileManager.default.fileExists(atPath: folder.appending("2")))
    }
}
