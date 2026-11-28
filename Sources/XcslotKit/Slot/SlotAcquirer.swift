import FileManagerProtocol
import Foundation

/// Takes a slot of a repository and a machine-wide build permit, waiting in line when they are all held.
package struct SlotAcquirer: Sendable {
    private static let pollMilliseconds = 2000
    private static let remindMilliseconds = 60000.0

    private let git: any GitRunning
    private let fileManager: any FileManagerProtocol
    private let lock: DirectoryLock
    private let clock: any Clocking
    private let reporter: any StatusReporting
    private let states: SlotStateStore

    /// Creates an acquirer; `lock` identifies this process as the holder.
    package init(
        git: some GitRunning,
        fileManager: some FileManagerProtocol,
        lock: DirectoryLock,
        clock: some Clocking,
        reporter: some StatusReporting,
    ) {
        self.git = git
        self.fileManager = fileManager
        self.lock = lock
        self.clock = clock
        self.reporter = reporter
        states = SlotStateStore(fileManager: fileManager)
    }

    /// Takes one of up to `count` slots, the cheapest to rebuild first, and returns its paths.
    package func acquireSlot(
        repository: Repository,
        head: String,
        count: Int,
        label: String,
        wait: WaitPolicy,
    ) async throws -> SlotPaths {
        let slots = (1 ... count).map { SlotPaths(repositoryDirectory: repository.directory, number: $0) }
        return try await waitFor(
            wait,
            what: "build slot",
            attempt: { try await attemptSlot(slots, repository: repository, head: head, label: label) },
            holders: { slots.compactMap { slot in lock.holder(of: slot.lock).map { describe("slot \(slot.number)", $0) } } },
        )
    }

    /// Takes one of `max` machine-wide permits and returns its folder.
    package func acquirePermit(root: String, max: Int, label: String, wait: WaitPolicy) async throws -> String {
        let permits = SlotPaths.permitsDirectory(root: root)
        return try await waitFor(
            wait,
            what: "build permit (maxConcurrent: \(max))",
            attempt: { try lock.tryPermit(in: permits, max: max, label: label) },
            holders: { lock.permitHolders(in: permits, max: max).map { describe("permit", $0) } },
        )
    }

    /// A slot's checkout is a detached git worktree, so build scripts that call git keep working. Returns whether it
    /// was created now.
    package func ensureCheckout(repository: Repository, slot: SlotPaths, head: String) async throws -> Bool {
        if fileManager.fileExists(atPath: slot.source.appending(".git")) {
            return false
        }
        try fileManager.createDirectory(atPath: slot.directory, withIntermediateDirectories: true)
        try states.recordMainCheckout(repository.main, in: repository.directory)
        // -f re-adds a slot whose folder was deleted by hand; the caller's worktree works for a bare repository too.
        _ = try await git.output(["worktree", "add", "-f", "--detach", slot.source, head], in: repository.worktree)
        return true
    }

    private func attemptSlot(_ slots: [SlotPaths], repository: Repository, head: String, label: String) async throws -> SlotPaths? {
        let candidates = slots.map { SlotCandidate(number: $0.number, state: states.read(at: $0.state)) }
        var distances: [String: Int] = [:]
        for case let slotHead? in Set(candidates.map(\.state.head)) {
            distances[slotHead] = try? await git.list(["diff", "--name-only", slotHead, head], in: repository.worktree).count
        }
        let order = SlotOrdering.order(candidates, worktree: repository.worktree) { distances[$0] }
        for number in order {
            let slot = SlotPaths(repositoryDirectory: repository.directory, number: number)
            try fileManager.createDirectory(atPath: slot.directory, withIntermediateDirectories: true)
            if lock.tryLock(slot.lock, label: label) {
                return slot
            }
        }
        return nil
    }

    private func describe(_ what: String, _ owner: LockOwner) -> String {
        "  \(what): \(owner.label), \(Int(((clock.now() - owner.since) / 1000).rounded()))s, pid \(owner.pid)"
    }

    /// Tries until the deadline, telling the caller once who holds what: a silent wait looks like a hang.
    private func waitFor<Got: Sendable>(
        _ wait: WaitPolicy,
        what: String,
        attempt: () async throws -> Got?,
        holders: () -> [String],
    ) async throws -> Got {
        var nextNotice = 0.0
        while true {
            if let got = try await attempt() {
                return got
            }
            let waited = clock.now() - wait.startedAt
            if waited >= wait.milliseconds {
                throw busy(what, waited: waited, wait: wait, holders: holders())
            }
            if waited >= nextNotice {
                let lines = nextNotice == 0
                    ? ["waiting for a \(what):"] + holders()
                    : ["still waiting for a \(what) (\(Int((waited / 1000).rounded()))s)"]
                reporter.note(lines.joined(separator: "\n"))
                nextNotice += Self.remindMilliseconds
            }
            await clock.sleep(milliseconds: Self.pollMilliseconds)
        }
    }

    private func busy(_ what: String, waited: Double, wait: WaitPolicy, holders: [String]) -> XcslotError {
        XcslotError(
            .slotsBusy,
            "Every \(what) is busy\(wait.milliseconds > 0 ? " after \(Int((waited / 1000).rounded()))s" : "")",
            hint: "Other builds hold them; wait and run the same command again. Do not stop another session's build.",
            details: ["holders": .array(holders.map(JSONValue.string))],
            next: [NextCommand.read(.status, why: "it shows which session holds each slot and for how long")],
        )
    }
}
