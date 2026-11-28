import FileManagerProtocol
import Foundation
import XcslotKit

/// Describes a worktree's build inputs, uncommitted and untracked changes included, using the same file set the slot
/// mirror copies (`TreeLister`), so the manifest and the slot cannot disagree about what a build input is.
package struct ManifestBuilder: Sendable {
    /// Paths hashed per git call, so the command line stays short.
    private static let batch = 400

    private let git: any GitRunning
    private let fileManager: any FileManagerProtocol
    private let memoPath: String

    /// Creates a builder that asks `git` and reads `fileManager`; `memoPath` is where it remembers file content ids.
    package init(git: some GitRunning, fileManager: some FileManagerProtocol, memoPath: String) {
        self.git = git
        self.fileManager = fileManager
        self.memoPath = memoPath
    }

    /// The manifest of `worktree`. Clean tracked files take the blob id git already has; the rest are hashed by git.
    package func build(worktree: String, includeIgnored: [String]) async throws -> InputManifest {
        let listed = try await TreeLister(git: git, fileManager: fileManager).list(top: worktree, includeIgnored: includeIgnored)
        let staged = try await stagedBlobs(in: worktree)
        let dirty = try await Set(git.list(["ls-files", "-m", "-d"], in: worktree))
        var blobs: [String: String] = [:]
        var toHash: [String] = []
        for path in listed where fileManager.fileExists(atPath: worktree.appending(path)) {
            if let blob = staged[path], !dirty.contains(path) {
                blobs[path] = blob
            } else {
                toHash.append(path)
            }
        }
        for (path, blob) in try await contentIDs(of: toHash, in: worktree) {
            blobs[path] = blob
        }
        return InputManifest(blobs: blobs)
    }

    /// The id of each file's content. A symbolic link is its target (git cannot hash one that points at a folder, and
    /// a build sees the link, not what it points at), a file whose size and mtime are remembered keeps its id, and
    /// only the rest is read, by git.
    private func contentIDs(of paths: [String], in worktree: String) async throws -> [String: String] {
        let store = ManifestMemoStore(fileManager: fileManager, path: memoPath)
        var memo = store.read()
        var ids: [String: String] = [:]
        var unknown: [(path: String, stat: StatSummary)] = []
        for path in paths {
            let full = worktree.appending(path)
            guard let stat = StatSummary(path: full) else {
                continue
            }
            if stat.isSymbolicLink {
                ids[path] = "link:" + ((try? fileManager.destinationOfSymbolicLink(atPath: full)) ?? "")
            } else if let known = memo.entries[path], known.size == stat.size, known.mtimeNanoseconds == stat.mtimeNanoseconds {
                ids[path] = known.blob
            } else {
                unknown.append((path, stat))
            }
        }
        let hashed = try await hashed(unknown.map(\.path), in: worktree)
        for (path, stat) in unknown {
            guard let blob = hashed[path] else {
                continue
            }
            ids[path] = blob
            memo.entries[path] = MemoEntry(size: stat.size, mtimeNanoseconds: stat.mtimeNanoseconds, blob: blob)
        }
        if !unknown.isEmpty {
            memo.entries = memo.entries.filter { ids[$0.key] != nil }
            store.write(memo)
        }
        return ids
    }

    private func stagedBlobs(in worktree: String) async throws -> [String: String] {
        var blobs: [String: String] = [:]
        for line in try await git.list(["ls-files", "-s"], in: worktree) {
            // "<mode> <blob> <stage>\t<path>"; a gitlink (160000) is a submodule, whose files are listed on their own.
            let halves = line.split(separator: "\t", maxSplits: 1).map(String.init)
            let fields = halves.first?.split(separator: " ").map(String.init) ?? []
            if halves.count == 2, fields.count == 3, fields[0] != "160000" {
                blobs[halves[1]] = fields[1]
            }
        }
        return blobs
    }

    private func hashed(_ paths: [String], in worktree: String) async throws -> [String: String] {
        var result: [String: String] = [:]
        for start in stride(from: 0, to: paths.count, by: Self.batch) {
            let chunk = Array(paths[start ..< min(start + Self.batch, paths.count)])
            let lines = try await git.output(["hash-object", "--"] + chunk, in: worktree).split(separator: "\n").map(String.init)
            for (path, blob) in zip(chunk, lines) {
                result[path] = blob
            }
        }
        return result
    }
}
