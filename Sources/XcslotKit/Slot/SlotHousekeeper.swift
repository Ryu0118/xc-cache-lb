import FileManagerProtocol
import Foundation

/// Removes slots, rotates logs and sweeps what is left behind. There is no daemon: the start of a command does the
/// daily pass, and a slot with a live lock is never removed, by anyone.
package struct SlotHousekeeper: Sendable {
    /// How many logs a repository keeps.
    package static let logsKept = 10
    private static let dayMilliseconds = 24.0 * 60 * 60 * 1000

    private let fileManager: any FileManagerProtocol
    private let lock: DirectoryLock
    private let states: SlotStateStore
    private let git: any GitRunning
    private let clock: any Clocking

    /// Creates a housekeeper; `lock` identifies this process as the one removing slots.
    package init(
        fileManager: some FileManagerProtocol,
        lock: DirectoryLock,
        git: some GitRunning,
        clock: some Clocking
    ) {
        self.fileManager = fileManager
        self.lock = lock
        self.git = git
        self.clock = clock
        states = SlotStateStore(fileManager: fileManager)
    }

    /// The numbers of the slots a repository folder holds, ascending.
    package func slotNumbers(in repositoryDirectory: String) -> [Int] {
        let names = (try? fileManager.contentsOfDirectory(atPath: repositoryDirectory)) ?? []
        return names.compactMap { name in name.allSatisfy(\.isASCIIDigit) ? Int(name) : nil }.sorted()
    }

    /// Every repository folder under the slots root, recognised by its `repo.json`.
    package func repositoryDirectories(in root: String) -> [String] {
        let names = ((try? fileManager.contentsOfDirectory(atPath: root)) ?? []).sorted()
        return names.map { root.appending($0) }.filter { fileManager.fileExists(atPath: $0.appending("repo.json")) }
    }

    /// Removes a slot unless a build holds it. The folder is renamed first, which is instant and atomic, so no build
    /// can start in a half-deleted slot; the gigabytes go afterwards.
    package func remove(_ slot: SlotPaths, main: String?) async -> Bool {
        guard fileManager.fileExists(atPath: slot.directory), lock.tryLock(slot.lock, label: "removing this slot") else {
            return false
        }
        let grave = slot.directory.parentPath.appending(".removed-\(slot.number)-\(Int(clock.now()))")
        do {
            try fileManager.moveItem(atPath: slot.directory, toPath: grave)
            try fileManager.removeItem(atPath: grave)
        } catch {
            return false
        }
        // The checkout was a registered git worktree; without this the repository keeps a dangling entry. A failure
        // only leaves the entry for the next prune.
        if let main, fileManager.fileExists(atPath: main) {
            _ = try? await git.output(["worktree", "prune"], in: main)
        }
        return true
    }

    /// Keeps the newest `keep` logs of a repository.
    package func rotateLogs(in repositoryDirectory: String, keep: Int = SlotHousekeeper.logsKept) {
        let directory = repositoryDirectory.appending("logs")
        let logs = ((try? fileManager.contentsOfDirectory(atPath: directory)) ?? []).filter { $0.hasSuffix(".log") }.sorted()
        for name in logs.dropLast(keep) {
            // Another run may rotate the same folder at once; a log that is already gone is the goal.
            try? fileManager.removeItem(atPath: directory.appending(name))
        }
    }

    /// At most once a day (or when `force`), removes the slots of repositories that are gone and the slots above
    /// `configuredSlots` that sat unused for a day.
    package func sweep(root: String, configuredSlots: Int, force: Bool = false) async -> SweepResult {
        var result = SweepResult()
        let stamp = root.appending(".swept")
        guard fileManager.fileExists(atPath: root), force || !sweptToday(stamp) else {
            return result
        }
        _ = fileManager.createFile(atPath: stamp, contents: Data())
        try? fileManager.setAttributes([.modificationDate: Date(timeIntervalSince1970: clock.now() / 1000)], ofItemAtPath: stamp)
        for directory in repositoryDirectories(in: root) {
            await sweepRepository(directory, configuredSlots: configuredSlots, into: &result)
        }
        return result
    }

    private func sweptToday(_ stamp: String) -> Bool {
        guard let modified = (try? fileManager.attributesOfItem(atPath: stamp))?[.modificationDate] as? Date else {
            return false
        }
        return clock.now() - modified.timeIntervalSince1970 * 1000 < Self.dayMilliseconds
    }

    private func sweepRepository(_ directory: String, configuredSlots: Int, into result: inout SweepResult) async {
        let main = states.mainCheckout(of: directory)
        let gone = main.map { !fileManager.fileExists(atPath: $0) } ?? true
        for number in slotNumbers(in: directory) {
            let slot = SlotPaths(repositoryDirectory: directory, number: number)
            let idle = clock.now() - (states.read(at: slot.state).usedAt ?? 0)
            let expired = number > configuredSlots && idle > Self.dayMilliseconds
            // Removal runs for a vanished repository too; only an expired slot of a live one is reported.
            if gone || expired, await remove(slot, main: main), !gone {
                result.expiredSlots.append(slot.directory)
            }
        }
        if gone, slotNumbers(in: directory).isEmpty {
            try? fileManager.removeItem(atPath: directory)
            result.orphanedRepos.append(directory)
        }
        rotateLogs(in: directory)
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}
