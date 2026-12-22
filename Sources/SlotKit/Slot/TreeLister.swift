import FileManagerProtocol
import Foundation

/// Lists the files of a worktree that a slot mirrors, as git sees them.
package struct TreeLister {
    /// A folder xcslot marks as holding products it handed out; such a folder is an output, never a build input.
    static let productsMarker = ".xcslot-products"

    let git: any GitRunning
    let fileManager: any FileManagerProtocol

    /// A lister that asks `git` and checks `fileManager`.
    package init(git: any GitRunning, fileManager: any FileManagerProtocol) {
        self.git = git
        self.fileManager = fileManager
    }

    /// Ignored files pulled in by `includeIgnored` must never drag fetched or generated trees along.
    private static let neverMirrored: Set = [".build", "DerivedData", "Derived", "Pods", "node_modules"]

    /// Tracked and untracked-unignored files, plus the ignored ones the project names as build inputs.
    package func list(top: String, includeIgnored: [String]) async throws -> [String] {
        let visible = try await visible(in: top, prefix: "")
        guard !includeIgnored.isEmpty else {
            return Self.entriesOnly(visible)
        }
        let ignored = try await git.list(["ls-files", "-oi", "--exclude-standard", "--"] + includeIgnored, in: top)
        return Self.entriesOnly(visible + ignored.filter { !Self.isNeverMirrored($0) })
    }

    /// The files git lists in a slot's checkout, tracked or not, without duplicates.
    func listSlot(_ source: String) async throws -> [String] {
        try await git.list(["ls-files", "-co", "--exclude-standard", "--deduplicate"], in: source)
    }

    /// git lists a nested repository or worktree as one entry with a trailing slash; it is not a file to copy.
    static func entriesOnly(_ paths: [String]) -> [String] {
        let handedOut = paths
            .filter { $0 == productsMarker || $0.hasSuffix("/" + productsMarker) }
            .map { String($0.dropLast(productsMarker.count)) }
        var seen = Set<String>()
        return paths.filter { path in
            !path.hasSuffix("/") && !handedOut.contains { path.hasPrefix($0) } && seen.insert(path).inserted
        }
    }

    private static func isNeverMirrored(_ path: String) -> Bool {
        path.split(separator: "/").dropLast().contains { folder in
            neverMirrored.contains(String(folder)) || folder.hasSuffix(".xcodeproj") || folder.hasSuffix(".xcworkspace")
        }
    }

    /// Tracked files and untracked ones git does not ignore, in the repository and in each checked-out repository a
    /// gitlink points at, from `top`. `--recurse-submodules` is not used: it lists a gitlink that `.gitmodules` does
    /// not name, or whose submodule is not checked out, as the folder itself, which is not a file to mirror or hash.
    private func visible(in top: String, prefix: String) async throws -> [String] {
        let directory = prefix.isEmpty ? top : top.appending(prefix)
        let staged = try await git.list(["ls-files", "-s"], in: directory)
        var found = try await git.list(["ls-files", "-o", "--exclude-standard"], in: directory)
            .map { prefix.isEmpty ? $0 : prefix.appending($0) }
        for entry in staged {
            guard let tab = entry.firstIndex(of: "\t") else {
                continue
            }
            let name = String(entry[entry.index(after: tab)...])
            let path = prefix.isEmpty ? name : prefix.appending(name)
            if !entry.hasPrefix("160000 ") {
                found.append(path)
            } else if fileManager.fileExists(atPath: top.appending(path, ".git")) {
                found += try await visible(in: top, prefix: path)
            }
        }
        return found
    }
}
