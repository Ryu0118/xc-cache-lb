import Foundation

/// Which processes are alive, identified by pid and start time so a reused pid is not mistaken for its dead owner.
package protocol ProcessTable: Sendable {
    /// A process's start time as `ps -o lstart=` prints it in UTC and the C locale, or nil when it is gone.
    func startOf(pid: Int32) -> String?
}

/// Reads start times from the kernel with `sysctl`, formatted exactly as `ps` prints them under `TZ=UTC LC_ALL=C`,
/// so a lock taken by an older xcslot that asked `ps` still compares equal.
package struct SysctlProcessTable: ProcessTable {
    package init() {}

    /// The start time of `pid`, or nil when no such process exists.
    package func startOf(pid: Int32) -> String? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, UInt32(query.count), &info, &size, nil, 0) == 0, size > 0, info.kp_proc.p_pid == pid else {
            return nil
        }
        let started = info.kp_proc.p_un.__p_starttime
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(started.tv_sec)))
    }
}
