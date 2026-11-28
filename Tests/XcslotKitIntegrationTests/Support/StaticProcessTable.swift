@testable import XcslotKit

/// A process table where exactly the listed pids are alive.
struct StaticProcessTable: ProcessTable {
    let alive: [Int32: String]

    func startOf(pid: Int32) -> String? {
        alive[pid]
    }
}
