import Foundation

/// The two passes of a sync over a prepared plan: remove what is gone, then copy what changed.
struct MirrorRun {
    let plan: MirrorPlan
    let slotSource: String
    let operations: MirrorOperations

    private var reader: FileEntryReader {
        operations.reader
    }

    /// Removals come first, so a path that turned from a file into a directory, or back, is free before the copy.
    func removeStale(inSlot paths: [String]) throws -> Int {
        let wanted = Set(plan.sources.map(\.path))
        let foldedCase = Dictionary(plan.sources.map { ($0.path.lowercased(), $0.path) }, uniquingKeysWith: { _, last in last })
        var known = Set<String>()
        var removed = 0
        var seen = Set<String>()
        for path in paths where !wanted.contains(path) && seen.insert(path).inserted {
            if try removeIfPresent(path, twin: foldedCase[path.lowercased()], known: &known) {
                removed += 1
            }
        }
        return removed
    }

    /// Copies what changed and records both sides of every mirrored file.
    func copyChanged(previous: [String: FileMirror]) throws -> (files: [String: FileMirror], changed: Int) {
        var files: [String: FileMirror] = [:]
        var known = Set<String>()
        var changed = 0
        for (path, source) in plan.sources {
            let inPlace = try operations.realParent(of: path, in: slotSource, known: &known) != nil
            let outcome = try update(path, source: source, inPlace: inPlace, before: previous[path])
            if outcome.changed {
                changed += 1
            }
            if let mirrored = outcome.destination {
                files[path] = FileMirror(source: source.stamp, destination: mirrored.stamp)
            }
        }
        return (files, changed)
    }

    private func removeIfPresent(_ path: String, twin: String?, known: inout Set<String>) throws -> Bool {
        guard try operations.realParent(of: path, in: slotSource, known: &known) != nil,
              let found = try reader.entry(at: slotSource.appending(path)),
              found.kind != .directory
        else {
            return false
        }
        return try removeOne(path, found: found, twin: twin)
    }

    /// Returns whether the path counts as removed. On a case-insensitive volume a case-only rename names the same
    /// file; it is renamed rather than deleted.
    private func removeOne(_ path: String, found: FileEntry, twin: String?) throws -> Bool {
        let fileManager = operations.fileManager
        if let twin, let twinFound = try reader.entry(at: slotSource.appending(twin)),
           twinFound.inode == found.inode, twinFound.device == found.device
        {
            let siblings = try fileManager.contentsOfDirectory(atPath: slotSource.appending(twin).parentPath)
            if siblings.contains(twin.lastComponent) {
                return false
            }
            try fileManager.moveItem(atPath: slotSource.appending(path), toPath: slotSource.appending(twin))
            return true
        }
        try fileManager.removeItem(atPath: slotSource.appending(path))
        return true
    }

    private struct Outcome {
        let changed: Bool
        let destination: FileEntry?
    }

    private func update(_ path: String, source: FileEntry, inPlace: Bool, before: FileMirror?) throws -> Outcome {
        let from = plan.top.appending(path)
        let to = slotSource.appending(path)
        let current = try reader.entry(at: to)
        if inPlace, let before, before.source == source.stamp, before.destination == current?.stamp {
            return Outcome(changed: false, destination: current)
        }
        if try !inPlace || !operations.sameContent(source: from, entry: source, destination: to) {
            try operations.makeParent(of: path, in: slotSource)
            try operations.copy(source: from, entry: source, destination: to)
            return try Outcome(changed: true, destination: reader.entry(at: to))
        }
        guard source.kind != .symlink, let current, current.permissions != source.permissions else {
            return Outcome(changed: false, destination: current)
        }
        try operations.fileManager.setAttributes([.posixPermissions: source.permissions], ofItemAtPath: to)
        return try Outcome(changed: true, destination: reader.entry(at: to))
    }
}
