import Foundation

/// How much room a volume has left.
package protocol FreeSpaceReading: Sendable {
    /// The bytes available to this user at `path`, or nil when they cannot be read.
    func availableBytes(at path: String) -> Int64?
    /// The size of the volume that holds `path`, or nil when it cannot be read.
    func volumeBytes(at path: String) -> Int64?
}

/// `statfs(2)`.
package struct StatfsFreeSpace: FreeSpaceReading {
    package init() {}

    /// The bytes available at `path`.
    package func availableBytes(at path: String) -> Int64? {
        var stats = statfs()
        guard statfs(path, &stats) == 0 else {
            return nil
        }
        return Int64(stats.f_bavail) * Int64(stats.f_bsize)
    }

    /// The size of the volume that holds `path`.
    package func volumeBytes(at path: String) -> Int64? {
        var stats = statfs()
        guard statfs(path, &stats) == 0 else {
            return nil
        }
        return Int64(stats.f_blocks) * Int64(stats.f_bsize)
    }
}
