import FileManagerProtocol
import Foundation

/// The file operations a mirror is made of. Every one keeps the two invariants of a warm slot: a file whose content is
/// unchanged is never touched, and a changed file gets a new mtime (an APFS clone carries the source's).
struct MirrorOperations {
    let fileManager: any FileManagerProtocol
    let reader: FileEntryReader

    init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
        reader = FileEntryReader(fileManager: fileManager)
    }

    /// Whether `destination` already holds what `source` holds.
    func sameContent(source: String, entry: FileEntry, destination: String) throws -> Bool {
        guard let found = try reader.entry(at: destination), found.kind != .directory,
              (entry.kind == .symlink) == (found.kind == .symlink)
        else {
            return false
        }
        if entry.kind == .symlink {
            return try fileManager.destinationOfSymbolicLink(atPath: source)
                == fileManager.destinationOfSymbolicLink(atPath: destination)
        }
        return entry.size == found.size && fileManager.contentsEqual(atPath: source, andPath: destination)
    }

    /// Copies one entry over whatever stands at `destination`, and stamps a regular file with the current time.
    func copy(source: String, entry: FileEntry, destination: String) throws {
        if try reader.entry(at: destination) != nil {
            try fileManager.removeItem(atPath: destination)
        }
        if entry.kind == .symlink {
            try fileManager.createSymbolicLink(
                atPath: destination,
                withDestinationPath: fileManager.destinationOfSymbolicLink(atPath: source),
            )
            return
        }
        try fileManager.copyItem(atPath: source, toPath: destination)
        try fileManager.setAttributes(
            [.posixPermissions: entry.permissions, .modificationDate: Date()],
            ofItemAtPath: destination,
        )
    }

    /// The real directories on the way to `path` inside `root`, or nil when a symlink or file is in the way.
    func realParent(of path: String, in root: String, known: inout Set<String>) throws -> String? {
        var directory = root
        for part in path.parentPath.split(separator: "/") where part != "." {
            directory = directory.appending(String(part))
            if known.contains(directory) {
                continue
            }
            guard try reader.entry(at: directory)?.kind == .directory else {
                return nil
            }
            known.insert(directory)
        }
        return directory
    }

    /// Makes `path`'s parent a real directory inside `root`, replacing a symlink or file that stands in its place.
    func makeParent(of path: String, in root: String) throws {
        var directory = root
        for part in path.parentPath.split(separator: "/") where part != "." {
            directory = directory.appending(String(part))
            let found = try reader.entry(at: directory)
            if found?.kind == .directory {
                continue
            }
            if found != nil {
                try fileManager.removeItem(atPath: directory)
            }
            try fileManager.createDirectory(atPath: directory, withIntermediateDirectories: false)
        }
    }
}
