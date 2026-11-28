import FileManagerProtocol
import Foundation

/// Locks made of folders: `mkdir` is atomic, so exactly one caller wins. A lock whose owner is gone is reclaimed, and
/// a lock is only ever released by the process that owns it.
package struct DirectoryLock: Sendable {
    /// The owner file is written right after `mkdir`; a lock without one for this long lost its owner in between.
    static let ownerlessGraceMilliseconds = 10_000.0

    private let fileManager: any FileManagerProtocol
    private let processes: any ProcessTable
    private let clock: any Clocking
    private let pid: Int32

    /// Creates the lock operations of process `pid`.
    package init(fileManager: some FileManagerProtocol, processes: some ProcessTable, clock: some Clocking, pid: Int32) {
        self.fileManager = fileManager
        self.processes = processes
        self.clock = clock
        self.pid = pid
    }

    /// The live holder of the lock at `directory`, if any.
    package func holder(of directory: String) -> LockOwner? {
        guard let owner = readOwner(in: directory) else {
            return nil
        }
        return isAlive(owner) ? owner : nil
    }

    /// Takes the lock at `directory` unless a live process holds it; a dead owner's lock is moved aside first.
    package func tryLock(_ directory: String, label: String) -> Bool {
        for attempt in 0 ..< 2 {
            do {
                try fileManager.createDirectory(atPath: directory, withIntermediateDirectories: false)
            } catch {
                guard attempt == 0, isStale(directory), breakStale(directory) else {
                    return false
                }
                continue
            }
            writeOwner(in: directory, label: label)
            return true
        }
        return false
    }

    /// Releases the lock only if this process still owns it.
    package func unlock(_ directory: String) {
        if readOwner(in: directory)?.pid == pid {
            remove(directory)
        }
    }

    /// One of `max` machine-wide permits for a heavy command, or nil when all are held.
    package func tryPermit(in permits: String, max: Int, label: String) throws -> String? {
        try fileManager.createDirectory(atPath: permits, withIntermediateDirectories: true)
        return (1 ... max).map { permitPath(permits, $0) }.first { tryLock($0, label: label) }
    }

    /// The live holders of the permits under `permits`.
    package func permitHolders(in permits: String, max: Int) -> [LockOwner] {
        (1 ... max).compactMap { holder(of: permitPath(permits, $0)) }
    }

    private func permitPath(_ permits: String, _ index: Int) -> String {
        permits.appending("permit-\(index)")
    }

    private func readOwner(in directory: String) -> LockOwner? {
        guard let data = fileManager.contents(atPath: directory.appending("owner.json")) else {
            return nil
        }
        return try? JSONDecoder().decode(LockOwner.self, from: data)
    }

    private func isAlive(_ owner: LockOwner) -> Bool {
        processes.startOf(pid: owner.pid) == (owner.startedUtc ?? owner.started)
    }

    private func isStale(_ directory: String) -> Bool {
        if let owner = readOwner(in: directory) {
            return !isAlive(owner)
        }
        guard let attributes = try? fileManager.attributesOfItem(atPath: directory),
              let modified = attributes[.modificationDate] as? Date
        else {
            return false
        }
        return clock.now() - modified.timeIntervalSince1970 * 1000 > Self.ownerlessGraceMilliseconds
    }

    private func writeOwner(in directory: String, label: String) {
        let started = processes.startOf(pid: pid) ?? ""
        let owner = LockOwner(pid: pid, started: started, startedUtc: started, label: label, since: clock.now())
        let temporary = directory.appending("owner.tmp")
        // A lock without a readable owner is reclaimed after the grace period, so a failed write only delays others.
        guard let data = try? JSONEncoder().encode(owner),
              fileManager.createFile(atPath: temporary, contents: data)
        else {
            return
        }
        try? fileManager.moveItem(atPath: temporary, toPath: directory.appending("owner.json"))
    }

    /// Moves a dead owner's lock aside. Only the holder of `<directory>.breaking` may, so no one moves a lock just
    /// retaken; that guard has an owner too, so a breaker that pauses keeps it for as long as it lives.
    private func breakStale(_ directory: String) -> Bool {
        let breaking = "\(directory).breaking"
        do {
            try fileManager.createDirectory(atPath: breaking, withIntermediateDirectories: false)
        } catch {
            if isStale(breaking) {
                remove(breaking)
            }
            return false
        }
        defer { remove(breaking) }
        writeOwner(in: breaking, label: "breaking a stale lock")
        guard isStale(directory) else {
            return false
        }
        let grave = "\(directory).stale-\(pid)-\(Int(clock.now()))"
        do {
            try fileManager.moveItem(atPath: directory, toPath: grave)
        } catch {
            return false
        }
        remove(grave)
        return true
    }

    private func remove(_ directory: String) {
        // Removal races with other processes doing the same; a folder that is already gone is the goal.
        try? fileManager.removeItem(atPath: directory)
    }
}
