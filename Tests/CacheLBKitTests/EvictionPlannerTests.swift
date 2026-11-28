@testable import CacheLBKit
import Testing

@Suite("What the storage policy removes")
struct EvictionPlannerTests {
    private static let day = 86_400_000.0
    private static let now = 100 * day
    private let debug = BuildKey(scheme: "App", configuration: "Debug")
    private let release = BuildKey(scheme: "App", configuration: "Release")

    private func record(
        _ id: String, slot: Int = 1, key: BuildKey? = nil, ageDays: Double = 0, hits: Int = 0, createdDaysAgo: Double? = nil,
    ) -> CandidateRecord {
        CandidateRecord(
            id: id, slot: slot, worktree: "/w", head: "h", keys: [key ?? debug], actions: ["build"],
            createdAt: Self.now - (createdDaysAgo ?? ageDays) * Self.day, buildMilliseconds: 1, compiledFiles: 1,
            lastPickedAt: Self.now - ageDays * Self.day, hits: hits,
        )
    }

    private func planner(_ policy: StoragePolicy) -> EvictionPlanner {
        EvictionPlanner(policy: policy, now: Self.now)
    }

    @Test("Over the limit, the least valuable candidates go first: old and unused before recent and often used")
    func leastValuableGoFirst() {
        let records = [record("old", ageDays: 9), record("used", ageDays: 9, hits: 20), record("fresh", ageDays: 0)]
        let plan = planner(StoragePolicy(maxCandidates: 2, maxPerSlot: 9)).plan(records, leased: [])
        #expect(plan.map(\.id) == ["old"])
        #expect(plan.first?.reason == .overCapacity)
    }

    @Test("A candidate a running build holds is never named, even when it is the least valuable")
    func leasedIsNeverNamed() {
        let records = [record("held", ageDays: 9), record("other", ageDays: 1)]
        let plan = planner(StoragePolicy(maxCandidates: 1, maxPerSlot: 9)).plan(records, leased: ["held"])
        #expect(plan.map(\.id) == ["other"])
        #expect(planner(StoragePolicy(maxCandidates: 1, maxPerSlot: 9)).plan(records, leased: ["held", "other"]).isEmpty)
    }

    @Test("The newest candidate of each build key outlives older ones of the same key while the limits allow")
    func newestOfEachKeyIsKept() {
        let records = [
            record("debug-old", key: debug, ageDays: 5, createdDaysAgo: 5), record("debug-new", key: debug, ageDays: 5, createdDaysAgo: 1),
            record("release", key: release, ageDays: 5),
        ]
        let plan = planner(StoragePolicy(maxCandidates: 2, maxPerSlot: 9)).plan(records, leased: [])
        #expect(plan.map(\.id) == ["debug-old"])
    }

    @Test("A hard limit still wins over keeping the newest of a key, so nothing grows without bound")
    func limitIsHard() {
        let records = [record("a", key: debug, ageDays: 3), record("b", key: release, ageDays: 1)]
        let plan = planner(StoragePolicy(maxCandidates: 1, maxPerSlot: 9)).plan(records, leased: [])
        #expect(plan.map(\.id) == ["a"])
    }

    @Test("Candidates not used for longer than the age limit expire, unless they are the newest of their key")
    func expiry() {
        let records = [
            record("stale", key: debug, ageDays: 30, createdDaysAgo: 30), record("fresher", key: debug, ageDays: 2, createdDaysAgo: 2),
            record("only", key: release, ageDays: 40),
        ]
        let plan = planner(StoragePolicy(maxCandidates: 9, maxPerSlot: 9, maxAgeDays: 14)).plan(records, leased: [])
        #expect(plan == [Eviction(id: "stale", reason: .expired)])
    }

    @Test("Each slot's path keeps at most its share")
    func perSlotLimit() {
        let records = (1 ... 4).map { record("s1-\($0)", slot: 1, ageDays: Double($0)) } + [record("s2", slot: 2)]
        let plan = planner(StoragePolicy(maxCandidates: 9, maxPerSlot: 2)).plan(records, leased: [])
        #expect(plan.count == 2)
        #expect(plan.allSatisfy { $0.reason == .slotOverCapacity && $0.id.hasPrefix("s1") })
    }

    @Test("One worktree's stream of builds does not push another worktree's candidate out of the slot")
    func iteratingWorktreeDoesNotCrowdOutOthers() {
        func own(_ id: String, ageDays: Double) -> CandidateRecord {
            CandidateRecord(
                id: id, slot: 1, worktree: "/w/a", head: "h", keys: [debug], actions: ["build"],
                createdAt: Self.now - ageDays * Self.day, buildMilliseconds: 1, compiledFiles: 1,
            )
        }
        let other = CandidateRecord(
            id: "other", slot: 1, worktree: "/w/b", head: "h", keys: [debug], actions: ["build"],
            createdAt: Self.now - 4 * Self.day, buildMilliseconds: 1, compiledFiles: 1,
        )
        let records = [own("a1", ageDays: 3), own("a2", ageDays: 2), own("a3", ageDays: 1), own("a4", ageDays: 0), other]
        let plan = planner(StoragePolicy(maxCandidates: 9, maxPerSlot: 4)).plan(records, leased: [])
        #expect(plan.map(\.id) == ["a1"])
    }
}
