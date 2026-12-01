import Foundation

/// What `lstat` says about one path: the kind of thing, and the numbers a sync compares.
struct FileEntry: Equatable {
    enum Kind {
        case regular, directory, symlink, other
    }

    let kind: Kind
    let size: Double
    /// Modification time in milliseconds since the epoch.
    let mtime: Double
    /// Type and permission bits together, like `st_mode`.
    let mode: Double
    let inode: UInt64
    let device: Int

    var stamp: FileStamp {
        FileStamp(size: size, mtime: mtime, mode: mode)
    }

    var permissions: Int {
        Int(mode) & 0o7777
    }
}

/// Reads `FileEntry` values with `lstat(2)`. A sync stats every mirrored file on both sides, so the file manager's
/// attribute dictionaries (about 50 µs each) would cost seconds on a large repository; `lstat` costs microseconds, and
/// reports the same mtime, mode and inode a build tool sees.
struct FileEntryReader {
    /// The entry at `path` without following a symlink, or nil when nothing is there. A listed path under what is now
    /// a file is gone, like a missing one; any other failure (a folder that cannot be read) is thrown.
    func entry(at path: String) throws -> FileEntry? {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            let code = errno
            if code == ENOENT || code == ENOTDIR {
                return nil
            }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        let mtime = Double(info.st_mtimespec.tv_sec) * 1000 + Double(info.st_mtimespec.tv_nsec) / 1_000_000
        return FileEntry(
            kind: Self.kind(of: info.st_mode),
            size: Double(info.st_size),
            mtime: mtime,
            mode: Double(info.st_mode),
            inode: UInt64(info.st_ino),
            device: Int(info.st_dev),
        )
    }

    private static func kind(of mode: mode_t) -> FileEntry.Kind {
        switch mode & S_IFMT {
        case S_IFREG: .regular
        case S_IFDIR: .directory
        case S_IFLNK: .symlink
        default: .other
        }
    }
}
