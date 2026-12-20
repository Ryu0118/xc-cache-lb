import SlotKit

/// Removes the candidates a policy says to, never one a running build holds, and one pruner at a time per repository.
package struct CandidatePruner: Sendable {
    private let layout: LBLayout
    private let store: CandidateStore
    private let leases: CandidateLeases
    private let residency: ResidencyStore
    private let lock: DirectoryLock
    private let space: any FreeSpaceReading
    private let clock: any Clocking
    private let policy: StoragePolicy

    package init(
        layout: LBLayout,
        store: CandidateStore,
        leases: CandidateLeases,
        residency: ResidencyStore,
        lock: DirectoryLock,
        space: some FreeSpaceReading,
        clock: some Clocking,
        policy: StoragePolicy,
    ) {
        self.layout = layout
        self.store = store
        self.leases = leases
        self.residency = residency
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
        let records = store.all().map(\.record)
        let planner = EvictionPlanner(policy: policy, now: clock.now())
        let evictions = planner.plan(records, leased: leased(records))
        for eviction in evictions {
            store.remove(eviction.id)
        }
        store.removeAbandoned(now: clock.now())
        store.emptyTrash()
        let freed = freeSpace(planner: planner)
        lock.unlock(layout.pruneLock)
        return evictions + freed
    }

    /// Below the free-space floor, removes the least valuable candidate and deletes it before measuring again, until
    /// the volume is above the floor or nothing removable is left. A removal only moves a folder to the trash, so the
    /// trash is emptied each time: otherwise the space never comes back and every candidate would go.
    private func freeSpace(planner: EvictionPlanner) -> [Eviction] {
        var evictions: [Eviction] = []
        while isBelowFloor() {
            let records = store.all().map(\.record)
            guard let victim = planner.victim(in: records, leased: keptForSpace(records), newest: planner.newestPerKey(records)) else {
                break
            }
            store.remove(victim.id)
            store.emptyTrash()
            evictions.append(Eviction(id: victim.id, reason: .lowDiskSpace))
        }
        return evictions
    }

    /// Whether the volume has less free space than the policy keeps; false when it cannot be read.
    private func isBelowFloor() -> Bool {
        let path = layout.repository.directory
        guard let free = space.availableBytes(at: path) else {
            return false
        }
        return free < policy.minimumFreeBytes(volumeBytes: space.volumeBytes(at: path))
    }

    private func leased(_ records: [CandidateRecord]) -> Set<String> {
        Set(records.map(\.id).filter(leases.isHeld))
    }

    /// The candidates removing which cannot make room: the held ones, and each one its slot's directory still equals.
    /// Such a candidate is a clone of that directory, every block shared, so deleting it frees next to nothing and
    /// loses the start the next build in that slot would have had. The slot's next build marks it unequal, and from
    /// then on its blocks are its own and removing it does free them.
    private func keptForSpace(_ records: [CandidateRecord]) -> Set<String> {
        let resident = records.filter { record in
            let slot = SlotPaths(repositoryDirectory: layout.repository.directory, number: record.slot)
            return residency.read(at: layout.residency(of: slot)).intact == record.id
        }
        return leased(records).union(resident.map(\.id))
    }

    /// Below the free-space floor, names only the first candidate to go: how much room a clone frees cannot be known in
    /// advance, so the next one is decided only after it is deleted.
    private func lowSpaceVictims(_ records: [CandidateRecord], planner: EvictionPlanner) -> [Eviction] {
        guard isBelowFloor() else {
            return []
        }
        let held = keptForSpace(records)
        let newest = planner.newestPerKey(records)
        return planner.victim(in: records, leased: held, newest: newest).map { [Eviction(id: $0.id, reason: .lowDiskSpace)] } ?? []
    }
}
