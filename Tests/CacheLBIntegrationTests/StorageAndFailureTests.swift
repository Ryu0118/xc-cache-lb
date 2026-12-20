import CacheLBKit
import FileManagerProtocol
import Foundation
import SlotKit
import Testing

@Suite("Failures, running builds and the limit on what is kept")
struct StorageAndFailureTests {
    private let harness: LBHarness

    init() throws {
        harness = try LBHarness()
    }

    @Test("a failed build saves nothing and leaves the cache it started from as it was")
    func failedBuildKeepsEveryCandidate() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let original = try #require(harness.candidateIDs().first)
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, ["Sources/Lib/F2.swift": "FAIL\n"])
        let failed = await harness.build(in: b)
        #expect(failed.code == 65)
        #expect(try harness.candidateIDs() == [original])
        #expect(try harness.candidateFile(original, "src/Sources/Lib/F2.swift") == "let f2 = 2\n")
        let again = await harness.build(in: repo)
        #expect(again.compiled.isEmpty)
        // The slot was changed by the failed build, so it is not taken for the candidate: it is restored.
        #expect(again.stderr.contains("restored candidate \(original)"))
    }

    // kills: saving only on exit 0, which made a build whose products were fine and whose tests failed cost a cold build next time
    @Test("a build that built and then failed its tests, or only failed to code sign, is saved and the next build starts warm from it", arguments: ["TESTS_BROKEN", "CODESIGN_BROKEN"])
    func builtButFailedIsSaved(_ marker: String) async throws {
        let repo = try await harness.makeRepo()
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, ["Sources/Lib/F2.swift": "// \(marker)\nlet f2 = 2\n"])
        let failed = await harness.build(in: b)
        #expect(failed.code == 65)
        let saved = try #require(try harness.candidateIDs().first)
        #expect(try harness.candidateIDs() == [saved])
        #expect(failed.stderr.contains("saved as candidate \(saved)"))
        try harness.scratch.write(b, ["Sources/Lib/F2.swift": "let f2 = 2\n"])
        let fixed = await harness.build(in: b)
        #expect(fixed.code == 0)
        #expect(fixed.compiled.map { $0.contains("/Sources/Lib/F2.swift") } == [true])
    }

    // kills: leaving the build data a cold start or a restore replaced in the trash until the build is over, which kept
    // tens of gigabytes on a volume that ran out of space while three slots built
    @Test("the build data a cold start or a restore replaces is deleted before xcodebuild runs")
    func replacedBuildDataIsGoneBeforeTheBuild() async throws {
        let repo = try await harness.makeRepo()
        let one = ["XC_CACHE_LB_SLOTS": "1"]
        #expect(await harness.build(in: repo, ["-configuration", "A"], environment: one).code == 0)
        let cold = await harness.build(in: repo, ["-configuration", "B"], environment: one)
        #expect(cold.stderr.contains("starting cold"))
        let restored = await harness.build(in: repo, ["-configuration", "A"], environment: one)
        #expect(restored.stderr.contains("restored candidate"))
        #expect(harness.trashWhileBuilding == [0, 0, 0])
    }

    @Test("seven worktrees on three slots never build more than three at once, and all of them build")
    func queueIsBoundedBySlots() async throws {
        let slow = try LBHarness(buildSeconds: 0.5)
        let repo = try await slow.makeRepo()
        var worktrees: [String] = []
        for index in 1 ... 7 {
            let worktree = try await slow.scratch.addWorktree(repo, "w\(index)")
            try slow.scratch.write(worktree, ["Sources/Lib/Own\(index).swift": "let own\(index) = \(index)\n"])
            worktrees.append(worktree)
        }
        let codes = await withTaskGroup(of: Int32.self) { group in
            for worktree in worktrees {
                group.addTask { await slow.build(in: worktree, environment: ["XC_CACHE_LB_SLOTS": "3"]).code }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(codes == Array(repeating: 0, count: 7))
        #expect(slow.highestConcurrency == 3)
    }

    @Test("a candidate a running build holds is never pruned, and goes once the build is over")
    func leasedCandidateIsKept() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        _ = await harness.build(in: repo, ["-configuration", "Release"])
        let ids = try harness.candidateIDs()
        #expect(ids.count == 2)
        let held = try #require(ids.first)
        let leases = try harness.leases(repository: repo)
        let lease = try #require(try leases.acquire(held, label: "a running build"))
        let pruned = await harness.run(["prune", "--from", repo], in: repo, environment: ["XC_CACHE_LB_MAX_CANDIDATES": "1"])
        #expect(try harness.candidateIDs() == [held])
        #expect((pruned.data?["removed"] as? [String])?.count == 1)
        leases.release(lease)
        let afterwards = await harness.run(["prune", "--from", repo], in: repo, environment: ["XC_CACHE_LB_MAX_CANDIDATES": "1"])
        #expect((afterwards.data?["removed"] as? [String]) == [])
    }

    @Test("many builds never keep more candidates than the limits allow, and nothing is left in the trash")
    func storageIsBounded() async throws {
        let repo = try await harness.makeRepo()
        let limits = ["XC_CACHE_LB_MAX_CANDIDATES": "3", "XC_CACHE_LB_MAX_PER_SLOT": "2"]
        for index in 1 ... 7 {
            let worktree = try await harness.scratch.addWorktree(repo, "w\(index)")
            try harness.scratch.write(worktree, ["Sources/Lib/F\(index % 4 + 1).swift": "let v = \(index)\n"])
            #expect(await harness.build(in: worktree, environment: limits).code == 0)
        }
        #expect(try harness.candidateIDs().count <= 2)
        #expect(try harness.trashIsEmpty())
    }

    @Test("settings that are not in range are a usage error, and so is a build with no arguments")
    func usageErrors() async throws {
        let repo = try await harness.makeRepo()
        let badSlots = await harness.build(in: repo, environment: ["XC_CACHE_LB_SLOTS": "0"])
        #expect(badSlots.code == 101)
        #expect(badSlots.error?["code"] as? String == "usage_error")
        #expect(await harness.run(["xcodebuild"], in: repo).code == 101)
    }

    @Test("a build that finds a pruner at work waits for it and still starts from its candidate")
    func leaseWaitsForThePruner() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        _ = await harness.build(in: repo, ["-configuration", "Release"])
        let release = try harness.holdPruneLock(repository: repo)
        let build = Task { await harness.build(in: repo) }
        try await Task.sleep(for: .milliseconds(400))
        release()
        let result = await build.value
        #expect(result.code == 0)
        #expect(result.stderr.contains("candidate"))
        #expect(!result.stderr.contains("starting cold"))
    }

    @Test("a publish that crashed leaves nothing behind once it is old enough, and a recent one is left alone")
    func abandonedPublishesAreRemoved() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let candidates = try harness.repositoryFolder().appending("candidates")
        let old = candidates.appending(".tmp-0000000000001-1-AAAAAA")
        let recent = candidates.appending(".tmp-\(String(format: "%013.0f", Date().timeIntervalSince1970 * 1000))-1-BBBBBB")
        for folder in [old, recent] {
            try FileManager.default.createDirectory(atPath: folder.appending("src"), withIntermediateDirectories: true)
        }
        _ = await harness.run(["prune", "--from", repo], in: repo)
        #expect(!FileManager.default.fileExists(atPath: old))
        #expect(FileManager.default.fileExists(atPath: recent))
    }

    @Test("a repository's own limits in .xcslot.json decide what is kept, and the environment still overrides them")
    func projectConfigSetsTheLimits() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        _ = await harness.build(in: repo, ["-configuration", "Release"])
        try harness.scratch.write(repo, [".xcslot.json": #"{"cacheStorage":{"maxCandidates":1}}"#])
        let status = await harness.run(["status", "--from", repo], in: repo)
        #expect(status.data?["maxCandidates"] as? Int == 1)
        let overridden = await harness.run(["prune", "--from", repo], in: repo, environment: ["XC_CACHE_LB_MAX_CANDIDATES": "5"])
        #expect((overridden.data?["removed"] as? [String]) == [])
        let pruned = await harness.run(["prune", "--from", repo], in: repo)
        #expect((pruned.data?["removed"] as? [String])?.count == 1)
        #expect(try harness.candidateIDs().count == 1)
    }
}
