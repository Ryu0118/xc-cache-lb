import FileManagerProtocol
import XcslotKit

/// Marks a candidate as in use by a running build, so pruning leaves it alone. A lease is a lock owned by a pid and
/// that process's start time, so a build that died stops holding it.
package struct CandidateLeases: Sendable {
    /// More builds than this at once on one candidate cannot happen: the slots bound them.
    private static let most = 64

    private let lock: DirectoryLock
    private let layout: LBLayout
    private let fileManager: any FileManagerProtocol

    package init(lock: DirectoryLock, layout: LBLayout, fileManager: some FileManagerProtocol) {
        self.lock = lock
        self.layout = layout
        self.fileManager = fileManager
    }

    /// Takes a lease on `id`; the returned folder is what `release` takes back. Nil when the candidate is gone.
    package func acquire(_ id: String, label: String) throws -> String? {
        let folder = layout.candidate(id)
        // The permit folder is created on demand; it must never bring a pruned candidate's folder back.
        guard fileManager.fileExists(atPath: folder.meta), let lease = try lock.tryPermit(in: folder.leases, max: Self.most, label: label) else {
            return nil
        }
        guard fileManager.fileExists(atPath: folder.meta) else {
            lock.unlock(lease)
            try? fileManager.removeItem(atPath: folder.directory)
            return nil
        }
        return lease
    }

    /// Gives a lease back.
    package func release(_ lease: String) {
        lock.unlock(lease)
    }

    /// Whether a live build holds a lease on `id`.
    package func isHeld(_ id: String) -> Bool {
        !lock.permitHolders(in: layout.candidate(id).leases, max: Self.most).isEmpty
    }
}
