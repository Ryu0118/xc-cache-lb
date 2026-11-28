import FileManagerProtocol
import XcslotKit

/// Takes a slot for a build: whichever free slot and candidate saved at its path leave the least to do. When no slot
/// is free it waits; it never waits for a particular slot, because every slot can start any build.
package struct SlotChooser: Sendable {
    private static let pollMilliseconds = 2000
    private static let remindMilliseconds = 60000.0

    private let layout: LBLayout
    private let store: CandidateStore
    private let leases: CandidateLeases
    private let lock: DirectoryLock
    private let clock: any Clocking
    private let reporter: any StatusReporting
    private let fileManager: any FileManagerProtocol

    package init(
        layout: LBLayout,
        store: CandidateStore,
        leases: CandidateLeases,
        lock: DirectoryLock,
        clock: some Clocking,
        reporter: some StatusReporting,
        fileManager: some FileManagerProtocol,
    ) {
        self.layout = layout
        self.store = store
        self.leases = leases
        self.lock = lock
        self.clock = clock
        self.reporter = reporter
        self.fileManager = fileManager
    }

    /// Takes a slot and leases the candidate chosen for it, waiting up to `wait` for a slot to free up.
    package func acquire(
        _ build: PreparedBuild,
        knowledge: BuildKnowledge,
        slots: Int,
        label: String,
        wait: WaitPolicy,
    ) async throws -> SlotPlacement {
        var nextNotice = 0.0
        while true {
            if let placement = try attempt(build, knowledge: knowledge, slots: slots, label: label) {
                return placement
            }
            let waited = clock.now() - wait.startedAt
            if waited >= wait.milliseconds {
                throw busy(waited: waited, wait: wait, slots: layout.slots(count: slots))
            }
            if waited >= nextNotice {
                reporter.note("waiting for a free slot (\(slots) slots, each holds one build)")
                nextNotice += Self.remindMilliseconds
            }
            await clock.sleep(milliseconds: Self.pollMilliseconds)
        }
    }

    /// One look at the slots: the best option among the free ones, taken. Nil when none is free or the best was lost
    /// to another build a moment earlier, which is a reason to look again, not to wait.
    private func attempt(_ build: PreparedBuild, knowledge: BuildKnowledge, slots: Int, label: String) throws -> SlotPlacement? {
        let stored = store.all()
        let residency = ResidencyStore(fileManager: fileManager)
        let free = layout.slots(count: slots).filter { lock.holder(of: $0.lock) == nil }.map { slot in
            FreeSlot(
                number: slot.number,
                resident: residency.read(at: layout.residency(of: slot)).intact,
                occupancy: stored.filter { $0.record.slot == slot.number }.count,
            )
        }
        let ranked = CandidateSelector(knowledge: knowledge).rank(build.selection, slots: free, candidates: stored)
        for option in ranked {
            let slot = SlotPaths(repositoryDirectory: layout.repository.directory, number: option.slot)
            if let placement = try take(slot, option: option, label: label) {
                return placement
            }
        }
        return nil
    }

    private func take(_ slot: SlotPaths, option: RankedOption, label: String) throws -> SlotPlacement? {
        try fileManager.createDirectory(atPath: slot.directory, withIntermediateDirectories: true)
        guard lock.tryLock(slot.lock, label: label) else {
            return nil
        }
        guard let candidate = option.candidate else {
            return SlotPlacement(slot: slot, option: option, lease: nil)
        }
        // Pruning may have removed the candidate between choosing and leasing; then this option is gone, not the slot.
        guard let lease = try leases.acquire(candidate.id, label: label) else {
            lock.unlock(slot.lock)
            return nil
        }
        return SlotPlacement(slot: slot, option: option, lease: lease)
    }

    private func busy(waited: Double, wait: WaitPolicy, slots: [SlotPaths]) -> XcslotError {
        let holders = slots.compactMap { slot in
            lock.holder(of: slot.lock).map { "  slot \(slot.number): \($0.label), pid \($0.pid)" }
        }
        return XcslotError(
            .slotsBusy,
            "Every slot is busy\(wait.milliseconds > 0 ? " after \(Int((waited / 1000).rounded()))s" : "")",
            hint: "Other builds hold them; wait and run the same command again, or see `xc-cache-lb status`. Do not stop another session's build.",
            details: ["holders": .array(holders.map(JSONValue.string))],
        )
    }
}
