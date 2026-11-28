import FileManagerProtocol
import Foundation
import XcslotKit

/// What a sweep removed.
package struct CacheSweepResult: Equatable, Sendable {
    /// Folders of repositories that no longer exist, and of repositories nothing built in for longer than they keep.
    package var repositories: [String] = []
    /// Slots of a repository still in use that sat unused for longer than it keeps them.
    package var slots: [String] = []

    package init(repositories: [String] = [], slots: [String] = []) {
        self.repositories = repositories
        self.slots = slots
    }
}

/// Removes build data nobody will use again: that of repositories that are gone or idle, and of idle slots. Candidates
/// are only ever a cache, so removing them costs a cold build and nothing else. A slot with a live lock and a candidate
/// with a live lease are never removed. Like `xcslot`, there is no daemon: a build does the daily pass at its start.
package struct CacheSweeper: Sendable {
    private static let dayMilliseconds = 24.0 * 60 * 60 * 1000

    private let dependencies: SlotDependencies
    private let settings: CacheLBSettings
    private let cloner: any Cloning

    package init(dependencies: SlotDependencies, settings: CacheLBSettings, cloner: some Cloning) {
        self.dependencies = dependencies
        self.settings = settings
        self.cloner = cloner
    }

    /// Sweeps every repository under the root, at most once a day unless `force`.
    package func sweep(force: Bool = false) async -> CacheSweepResult {
        var result = CacheSweepResult()
        let root = settings.root
        let fileManager = dependencies.fileManager
        let stamp = root.appending(".lb-swept")
        guard fileManager.fileExists(atPath: root), force || !sweptToday(stamp) else {
            return result
        }
        // One sweep at a time: builds start together, and every one of them would otherwise sweep.
        let lockPath = root.appending(".lb-sweep.lock")
        guard dependencies.lock.tryLock(lockPath, label: "sweep") else {
            return result
        }
        defer { dependencies.lock.unlock(lockPath) }
        _ = fileManager.createFile(atPath: stamp, contents: Data())
        try? fileManager.setAttributes([.modificationDate: Date(timeIntervalSince1970: dependencies.clock.now() / 1000)], ofItemAtPath: stamp)
        let housekeeper = SlotHousekeeper(
            fileManager: fileManager, lock: dependencies.lock, git: dependencies.git, clock: dependencies.clock,
        )
        // Repositories that are gone, and slots above the configured count: xcslot's own rules.
        let gone = await housekeeper.sweep(root: root, configuredSlots: settings.slots, force: true)
        result.repositories += gone.orphanedRepos
        for directory in housekeeper.repositoryDirectories(in: root) {
            await sweepIdle(directory, housekeeper: housekeeper, into: &result)
        }
        return result
    }

    private func sweptToday(_ stamp: String) -> Bool {
        guard let modified = (try? dependencies.fileManager.attributesOfItem(atPath: stamp))?[.modificationDate] as? Date else {
            return false
        }
        return dependencies.clock.now() - modified.timeIntervalSince1970 * 1000 < Self.dayMilliseconds
    }

    private func sweepIdle(_ directory: String, housekeeper: SlotHousekeeper, into result: inout CacheSweepResult) async {
        let fileManager = dependencies.fileManager
        let states = SlotStateStore(fileManager: fileManager)
        let main = states.mainCheckout(of: directory)
        let project = main.flatMap { try? ConfigLoader(fileManager: fileManager).loadProject(worktree: $0).cacheStorage }
        let keeps = settings.policy(project: project ?? CacheStorageConfig()).maxAgeDays * Self.dayMilliseconds
        let layout = LBLayout(repository: Repository(worktree: main ?? directory, main: main ?? directory, directory: directory))
        let store = CandidateStore(layout: layout, fileManager: fileManager, cloner: cloner)
        let slots = housekeeper.slotNumbers(in: directory).map { SlotPaths(repositoryDirectory: directory, number: $0) }
        // A slot that has never recorded a use (just created, or being set up by a build that has not locked it yet) is
        // not idle: only a recorded time is evidence.
        let used = slots.compactMap { slot in states.read(at: slot.state).usedAt.map { (slot: slot, at: $0) } }
        let candidates = store.all().map(\.record)
        let lastUse = max(used.map(\.at).max() ?? 0, candidates.map(\.lastPickedAt).max() ?? 0)
        let unrecorded = slots.count - used.count
        let now = dependencies.clock.now()
        let repositoryIdle = lastUse > 0 && unrecorded == 0 && now - lastUse > keeps
        for entry in used where repositoryIdle || now - entry.at > keeps {
            if await housekeeper.remove(entry.slot, main: main), !repositoryIdle {
                result.slots.append(entry.slot.directory)
            }
        }
        guard repositoryIdle else {
            return
        }
        let leases = CandidateLeases(lock: dependencies.lock, layout: layout, fileManager: fileManager)
        for record in candidates where !leases.isHeld(record.id) {
            store.remove(record.id)
        }
        store.emptyTrash()
        if housekeeper.slotNumbers(in: directory).isEmpty, store.all().isEmpty {
            try? fileManager.removeItem(atPath: directory)
            result.repositories.append(directory)
        }
    }
}
