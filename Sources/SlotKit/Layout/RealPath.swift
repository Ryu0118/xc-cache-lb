import Foundation

/// The real path of something that exists: every symlink resolved, `/private` kept, which is how git reports a
/// worktree. `URL.resolvingSymlinksInPath` strips `/private`, so it cannot stand in.
package enum RealPath {
    /// `path` with symlinks resolved, or `path` itself when nothing is there.
    package static func of(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else {
            return path
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
