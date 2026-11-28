/// Who holds a lock: a process identified by pid and start time, so a reused pid cannot hold a dead lock.
package struct LockOwner: Equatable, Sendable, Codable {
    /// The owning process.
    package let pid: Int32
    /// Its start time as `ps` prints it in UTC (older versions wrote the caller's local time here).
    package let started: String
    /// The same in UTC; present in every lock written by a current version.
    package let startedUtc: String?
    /// What the holder is doing, shown to whoever waits.
    package let label: String
    /// When it took the lock, in milliseconds since the epoch.
    package let since: Double

    package init(pid: Int32, started: String, startedUtc: String?, label: String, since: Double) {
        self.pid = pid
        self.started = started
        self.startedUtc = startedUtc
        self.label = label
        self.since = since
    }
}
