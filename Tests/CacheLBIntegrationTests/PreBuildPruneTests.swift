@testable import CacheLBKit
import Foundation
@testable import SlotKit
import Testing

@Suite("A build makes room on the disk before it takes a slot")
struct PreBuildPruneTests {
    private let harness: LBHarness

    init() throws {
        harness = try LBHarness()
    }

    // kills: pruning only after a successful build, so that a disk filled by earlier candidates is never relieved by a failing or killed build
    @Test("A build that fails still removes candidates until free space reaches the floor, because it pruned before it started")
    func failingBuildStillPrunedBeforeItStarted() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(3, in: repo)
        try harness.vacateSlots()
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, ["Sources/Lib/F2.swift": "FAIL\n"])
        let space = try FakeDiskSpace(repositoryFolder: harness.repositoryFolder(), baseFree: 5 << 30)
        let failed = await harness.build(in: b, environment: ["XC_CACHE_LB_MIN_FREE_GB": "25"], space: space)
        #expect(failed.code == 65)
        let remaining = try harness.candidateIDs()
        #expect(remaining.count == 1)
        #expect(Set(saved).isSuperset(of: remaining))
        #expect(try harness.trashIsEmpty())
    }

    // kills: a before-build prune with an inverted comparison, which removes candidates while the floor is already met
    @Test("A build with enough free space removes nothing before it starts")
    func enoughSpaceRemovesNothingBeforeTheBuild() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(3, in: repo)
        try harness.vacateSlots()
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, ["Sources/Lib/F2.swift": "FAIL\n"])
        let space = try FakeDiskSpace(repositoryFolder: harness.repositoryFolder(), baseFree: 100 << 30)
        let failed = await harness.build(in: b, environment: ["XC_CACHE_LB_MIN_FREE_GB": "25"], space: space)
        #expect(failed.code == 65)
        #expect(try harness.candidateIDs() == saved.sorted())
    }
}
