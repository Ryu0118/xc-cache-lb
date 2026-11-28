import XcslotKit

/// A process table where exactly the listed pids are alive.
package struct StaticProcessTable: ProcessTable {
    package let alive: [Int32: String]

    package init(alive: [Int32: String]) {
        self.alive = alive
    }

    package func startOf(pid: Int32) -> String? {
        alive[pid]
    }
}
