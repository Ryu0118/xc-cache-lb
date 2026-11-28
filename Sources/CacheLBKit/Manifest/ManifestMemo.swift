import FileManagerProtocol
import Foundation

/// What was learned about one file's content, valid for as long as its size and mtime are as they were. It is how a
/// manifest avoids reading gigabytes again: a build that did not change a file did not change its mtime either, and
/// a tool that sees mtimes cannot tell the difference.
struct MemoEntry: Codable, Equatable {
    let size: Int64
    let mtimeNanoseconds: Int64
    let blob: String
}

/// The remembered blob ids, by path relative to the worktree.
struct ManifestMemo: Codable, Equatable {
    var entries: [String: MemoEntry] = [:]
}

/// Reads and writes the memo of a repository.
struct ManifestMemoStore {
    let fileManager: any FileManagerProtocol
    let path: String

    func read() -> ManifestMemo {
        fileManager.contents(atPath: path).flatMap { try? JSONDecoder().decode(ManifestMemo.self, from: $0) } ?? ManifestMemo()
    }

    func write(_ memo: ManifestMemo) {
        // Only a speed-up: a memo that cannot be written is hashed again next time.
        try? AtomicFile(fileManager: fileManager).write(JSONEncoder().encode(memo), to: path)
    }
}

/// What `lstat` says about a path, as far as the manifest needs it.
struct StatSummary {
    let isSymbolicLink: Bool
    let size: Int64
    let mtimeNanoseconds: Int64

    init?(path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            return nil
        }
        isSymbolicLink = info.st_mode & S_IFMT == S_IFLNK
        size = Int64(info.st_size)
        mtimeNanoseconds = Int64(info.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(info.st_mtimespec.tv_nsec)
    }
}
