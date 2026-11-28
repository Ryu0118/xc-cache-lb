import XcslotKit
import Synchronization

/// A process table where exactly the listed pids are alive; `onLookup` lets a test interleave another caller.
package final class FakeProcessTable: ProcessTable {
    private let alive: Mutex<[Int32: String]>
    private let onLookup: @Sendable (Int32) -> Void

    package init(alive: [Int32: String], onLookup: @escaping @Sendable (Int32) -> Void = { _ in }) {
        self.alive = Mutex(alive)
        self.onLookup = onLookup
    }

    package func startOf(pid: Int32) -> String? {
        onLookup(pid)
        return alive.withLock { $0[pid] }
    }

    package func kill(_ pid: Int32) {
        alive.withLock { _ = $0.removeValue(forKey: pid) }
    }
}
