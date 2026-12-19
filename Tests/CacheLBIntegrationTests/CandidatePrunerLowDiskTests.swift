@testable import CacheLBKit
import Foundation
@testable import SlotKit
import Testing

@Suite("Pruning for free disk space removes until the floor is met, and only what it may")
struct CandidatePrunerLowDiskTests {
    private static let gib: Int64 = 1 << 30
    private static let day = 86_400_000.0
    private let harness: LBHarness

    init() throws {
        harness = try LBHarness()
    }

    private func makePruner(
        _ repo: String, baseFreeGiB: Int64?, volume: Int64? = nil, policy: StoragePolicy,
    ) throws -> CandidatePruner {
        let space = try FakeDiskSpace(repositoryFolder: harness.repositoryFolder(), baseFree: baseFreeGiB.map { $0 * Self.gib }, volume: volume)
        return try harness.pruner(repository: repo, space: space, policy: policy)
    }

    private func floorPolicy(_ gib: Int64) -> StoragePolicy {
        StoragePolicy(minFreeBytes: gib * Self.gib)
    }

    // kills: stopping after one removal, removing everything, `>` instead of `>=` at the floor, and measuring before the folders are really gone
    @Test("It removes until free space reaches the floor, stops exactly there, and a folder counts as freed only once it is deleted", arguments: [
        FloorScenario(baseGiB: 5, floorGiB: 25, removed: 2),
        FloorScenario(baseGiB: 5, floorGiB: 26, removed: 3),
        FloorScenario(baseGiB: 5, floorGiB: 6, removed: 1),
        FloorScenario(baseGiB: 5, floorGiB: 5, removed: 0),
        FloorScenario(baseGiB: 5, floorGiB: 0, removed: 0),
    ])
    func stopsAtTheFloor(_ scenario: FloorScenario) async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(4, in: repo)
        try harness.vacateSlots()
        let pruner = try makePruner(repo, baseFreeGiB: scenario.baseGiB, policy: floorPolicy(scenario.floorGiB))
        let removed = pruner.prune()
        #expect(removed.count == scenario.removed)
        #expect(removed.allSatisfy { $0.reason == .lowDiskSpace })
        let remaining = try harness.candidateIDs()
        #expect(remaining.count == 4 - scenario.removed)
        #expect(Set(remaining).union(removed.map(\.id)) == Set(saved))
        #expect(Set(remaining).isDisjoint(with: removed.map(\.id)))
        #expect(try harness.trashIsEmpty())
    }

    // kills: a low-disk loop that ignores leases, one that never ends when nothing is left to remove, and a lease that outlives its build
    @Test("A candidate a running build holds is never removed, the pruner stops when nothing else is left, and the rest goes once the lease is released")
    func leasedCandidatesSurviveAnImpossibleFloor() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(4, in: repo)
        try harness.vacateSlots()
        let leases = try harness.leases(repository: repo)
        let held = Array(saved.prefix(2))
        let leaseNames = try held.map { try #require(try leases.acquire($0, label: "a running build")) }
        let pruner = try makePruner(repo, baseFreeGiB: 0, policy: floorPolicy(1000))
        let removed = pruner.prune()
        #expect(Set(removed.map(\.id)) == Set(saved.suffix(2)))
        #expect(removed.allSatisfy { $0.reason == .lowDiskSpace })
        #expect(try harness.candidateIDs() == held.sorted())
        leaseNames.forEach { leases.release($0) }
        let afterwards = pruner.prune()
        #expect(Set(afterwards.map(\.id)) == Set(held))
        #expect(try harness.candidateIDs().isEmpty)
    }

    // kills: pruning for space that is not needed, and pruning when free space is exactly the floor
    @Test("Nothing is removed for space when free space is already at or above the floor")
    func enoughSpaceRemovesNothing() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(3, in: repo)
        try harness.vacateSlots()
        let roomy = try makePruner(repo, baseFreeGiB: 100, policy: floorPolicy(50))
        #expect(roomy.plan().isEmpty)
        #expect(roomy.prune().isEmpty)
        let exact = try makePruner(repo, baseFreeGiB: 50, policy: floorPolicy(50))
        #expect(exact.plan().isEmpty)
        #expect(exact.prune().isEmpty)
        #expect(try harness.candidateIDs() == saved.sorted())
    }

    // kills: treating an unreadable volume as "no room left" and deleting the whole cache
    @Test("When free space cannot be read, nothing is removed for space")
    func unreadableFreeSpaceRemovesNothing() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(3, in: repo)
        try harness.vacateSlots()
        let pruner = try makePruner(repo, baseFreeGiB: nil, policy: floorPolicy(1000))
        #expect(pruner.plan().isEmpty)
        #expect(pruner.prune().isEmpty)
        #expect(try harness.candidateIDs() == saved.sorted())
    }

    // kills: a dry run that deletes, one that lists every candidate the loop would reach, and one that names a leased candidate
    @Test("The plan names at most one candidate for space, removes nothing, and never names a leased one")
    func planNamesOneAndRemovesNothing() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(4, in: repo)
        try harness.vacateSlots()
        let pruner = try makePruner(repo, baseFreeGiB: 0, policy: floorPolicy(1000))
        let plan = pruner.plan()
        #expect(plan.count == 1)
        #expect(plan.first?.reason == .lowDiskSpace)
        #expect(try harness.candidateIDs() == saved.sorted())
        let leases = try harness.leases(repository: repo)
        for id in saved {
            _ = try #require(try leases.acquire(id, label: "a running build"))
        }
        #expect(pruner.plan().isEmpty)
        #expect(pruner.prune().isEmpty)
        #expect(try harness.candidateIDs() == saved.sorted())
    }

    // kills: measuring free space before the count limit's removals are carried out, which removes one candidate too many
    @Test("Removals for the count limit are carried out before free space is measured, and every removal is returned with its own reason")
    func capacityRemovalsComeFirst() async throws {
        let repo = try await harness.makeRepo()
        _ = try await harness.saveCandidates(4, in: repo)
        try harness.vacateSlots()
        let policy = StoragePolicy(maxCandidates: 3, minFreeBytes: 25 * Self.gib)
        let pruner = try makePruner(repo, baseFreeGiB: 5, policy: policy)
        let removed = pruner.prune()
        #expect(removed.count == 2)
        #expect(removed.filter { $0.reason == .overCapacity }.count == 1)
        #expect(removed.filter { $0.reason == .lowDiskSpace }.count == 1)
        #expect(try harness.candidateIDs().count == 2)
    }

    // kills: ignoring the newest-of-each-key rule in the low-disk loop, and not giving it up when nothing else is left
    @Test("The newest candidate of a build key outlives older ones of that key, and goes only when nothing else can")
    func newestOfAKeyIsKeptUntilNothingElseIsLeft() async throws {
        let repo = try await harness.makeRepo()
        let older = try #require(try await harness.saveCandidates(1, in: repo).first)
        let beforeRelease = try Set(harness.candidateIDs())
        #expect(await harness.build(in: repo, ["-configuration", "Release"]).code == 0)
        let release = try #require(try Set(harness.candidateIDs()).subtracting(beforeRelease).first)
        let other = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(other, ["Sources/Lib/F2.swift": "let f2 = 20\n"])
        let beforeNewer = try Set(harness.candidateIDs())
        #expect(await harness.build(in: other, ["-configuration", "Config0"]).code == 0)
        let newer = try #require(try Set(harness.candidateIDs()).subtracting(beforeNewer).first)
        let now = Date().timeIntervalSince1970 * 1000
        // `older` is the older Config0 candidate but used lately and often; `newer` is the newest of its key and idle, so it is the least valuable.
        try harness.setUsage(older, createdAt: now - 3 * Self.day, lastPickedAt: now, hits: 50)
        try harness.setUsage(release, createdAt: now - 2 * Self.day, lastPickedAt: now, hits: 50)
        try harness.setUsage(newer, createdAt: now - 1 * Self.day, lastPickedAt: now - 10 * Self.day, hits: 0)
        try harness.vacateSlots()
        let one = try makePruner(repo, baseFreeGiB: 5, policy: floorPolicy(15)).prune()
        #expect(one.map(\.id) == [older])
        let two = try makePruner(repo, baseFreeGiB: 5, policy: floorPolicy(15)).prune()
        #expect(two.map(\.id) == [newer])
        #expect(try harness.candidateIDs() == [release])
    }

    // kills: deleting, to make room, the candidate a slot still equals: a clone sharing every block with the slot, so it
    // frees next to nothing and only throws away the next build's warm start (every saved StudyLegends cache went this way)
    @Test("Below the floor, a candidate its slot still equals is kept, and goes for space once a later build in the slot changed it")
    func candidateItsSlotStillEqualsIsKept() async throws {
        let repo = try await harness.makeRepo()
        let saved = try #require(try await harness.saveCandidates(1, in: repo).first)
        let pruner = try makePruner(repo, baseFreeGiB: 0, policy: floorPolicy(1000))
        #expect(pruner.plan().isEmpty)
        #expect(pruner.prune().isEmpty)
        #expect(try harness.candidateIDs() == [saved])
        try harness.vacateSlots()
        #expect(pruner.prune().map(\.id) == [saved])
        #expect(try harness.candidateIDs().isEmpty)
    }

    // kills: the same deletion done by the build itself, right after it saved the candidate, in its own prune
    @Test("A build on a volume below the floor keeps the candidate it has just saved, and the next build starts from it")
    func buildKeepsItsOwnCandidateBelowTheFloor() async throws {
        let repo = try await harness.makeRepo()
        let space = StuckDiskSpace()
        let low = ["XC_CACHE_LB_MIN_FREE_GB": "1000"]
        #expect(await harness.build(in: repo, environment: low, space: space).code == 0)
        let saved = try #require(try harness.candidateIDs().first)
        #expect(try harness.candidateIDs() == [saved])
        try harness.scratch.write(repo, ["Sources/Lib/F2.swift": "let f2 = 20\n"])
        let next = await harness.build(in: repo, environment: low, space: space)
        #expect(next.code == 0)
        #expect(next.compiled.map { $0.contains("/Sources/Lib/F2.swift") } == [true])
    }

    // kills: a low-disk loop that bypasses the prune lock, and one that leaves the lock held
    @Test("While another pruner is at work this one removes nothing, and it works again once that one is done")
    func anotherPrunerMakesItANoOp() async throws {
        let repo = try await harness.makeRepo()
        let saved = try await harness.saveCandidates(3, in: repo)
        try harness.vacateSlots()
        let pruner = try makePruner(repo, baseFreeGiB: 0, policy: floorPolicy(1000))
        let release = try harness.holdPruneLock(repository: repo)
        #expect(pruner.prune().isEmpty)
        #expect(try harness.candidateIDs() == saved.sorted())
        release()
        #expect(pruner.prune().count == 3)
    }

    // kills: ignoring the volume size when no floor is set, a floor taken from the wrong unit, and nil being treated as zero
    @Test("With no floor set, the default floor is 50 GiB or a tenth of the volume, and an explicit 0 means no floor", arguments: [
        DefaultFloorScenario(minFreeGiB: nil, volumeGiB: nil, freeGiB: 45, removed: 1),
        DefaultFloorScenario(minFreeGiB: nil, volumeGiB: 100, freeGiB: 45, removed: 1),
        DefaultFloorScenario(minFreeGiB: nil, volumeGiB: 100, freeGiB: 60, removed: 0),
        DefaultFloorScenario(minFreeGiB: nil, volumeGiB: 1024, freeGiB: 100, removed: 1),
        DefaultFloorScenario(minFreeGiB: nil, volumeGiB: 1024, freeGiB: 90, removed: 2),
        DefaultFloorScenario(minFreeGiB: nil, volumeGiB: 1024, freeGiB: 103, removed: 0),
        DefaultFloorScenario(minFreeGiB: 0, volumeGiB: 1024, freeGiB: 1, removed: 0),
    ])
    func defaultFloor(_ scenario: DefaultFloorScenario) async throws {
        let repo = try await harness.makeRepo()
        _ = try await harness.saveCandidates(4, in: repo)
        try harness.vacateSlots()
        let policy = StoragePolicy(minFreeBytes: scenario.minFreeGiB.map { $0 * Self.gib })
        let pruner = try makePruner(repo, baseFreeGiB: scenario.freeGiB, volume: scenario.volumeGiB.map { $0 * Self.gib }, policy: policy)
        #expect(pruner.prune().count == scenario.removed)
        #expect(try harness.candidateIDs().count == 4 - scenario.removed)
    }

    struct FloorScenario: CustomTestStringConvertible, Sendable {
        let baseGiB: Int64
        let floorGiB: Int64
        let removed: Int
        var testDescription: String {
            "free \(baseGiB) GiB, floor \(floorGiB) GiB, 10 GiB per candidate -> \(removed) removed"
        }
    }

    struct DefaultFloorScenario: CustomTestStringConvertible, Sendable {
        let minFreeGiB: Int64?
        let volumeGiB: Int64?
        let freeGiB: Int64
        let removed: Int
        var testDescription: String {
            "minFree \(minFreeGiB.map(String.init) ?? "nil"), volume \(volumeGiB.map(String.init) ?? "nil") GiB, free \(freeGiB) GiB -> \(removed) removed"
        }
    }
}

/// A volume far below any floor that deleting a candidate does not relieve, as when every candidate shares its blocks.
private struct StuckDiskSpace: FreeSpaceReading {
    func availableBytes(at _: String) -> Int64? {
        1 << 30
    }

    func volumeBytes(at _: String) -> Int64? {
        nil
    }
}
