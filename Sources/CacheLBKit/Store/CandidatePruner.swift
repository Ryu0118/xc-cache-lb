import XcslotKit

/// Removes the candidates a policy says to, never one a running build holds, and one pruner at a time per repository.
package struct CandidatePruner: Sendable {
    private let layout: LBLayout
    private let store: CandidateStore
    private let leases: CandidateLeases
    private let lock: DirectoryLock
    private let space: any FreeSpaceReading
    private let clock: any Clocking
    private let policy: StoragePolicy

    package init(
        layout: LBLayout,
        store: CandidateStore,
        leases: CandidateLeases,
        lock: DirectoryLock,
        space: some FreeSpaceReading,
        clock: some Clocking,
        policy: StoragePolicy,
    ) {
        self.layout = layout
        self.store = store
        self.leases = leases
        self.lock = lock
        self.space = space
        self.clock = clock
        self.policy = policy
    }

    /// What the policy would remove now, without removing it.
    package func plan() -> [Eviction] {
        let records = store.all().map(\.record)
        let planner = EvictionPlanner(policy: policy, now: clock.now())
        var evictions = planner.plan(records, leased: leased(records))
        evictions += lowSpaceVictims(records.filter { record in !evictions.contains { $0.id == record.id } }, planner: planner)
        return evictions
    }

    /// Removes what the policy says to and returns it. Another pruner running at the same time makes this a no-op.
    @discardableResult
    package func prune() -> [Eviction] {
        guard lock.tryLock(layout.pruneLock, label: "prune") else {
            return []
        }
        let evictions = plan()
        for eviction in evictions {
            store.remove(eviction.id)
        }
        store.removeAbandoned(now: clock.now())
        // Deleting is slow and needs no lock: what was moved to the trash is out of reach of every build.
        lock.unlock(layout.pruneLock)
        store.emptyTrash()
        return evictions
    }

    private func leased(_ records: [CandidateRecord]) -> Set<String> {
        Set(records.map(\.id).filter(leases.isHeld))
    }

    /// Below the free-space floor, removes one at a time: how much room a clone frees cannot be known in advance.
    private func lowSpaceVictims(_ records: [CandidateRecord], planner: EvictionPlanner) -> [Eviction] {
        guard let free = space.availableBytes(at: layout.repository.directory), free < policy.minFreeBytes else {
            return []
        }
        let held = leased(records)
        let newest = planner.newestPerKey(records)
        return planner.victim(in: records, leased: held, newest: newest).map { [Eviction(id: $0.id, reason: .lowDiskSpace)] } ?? []
    }
}
