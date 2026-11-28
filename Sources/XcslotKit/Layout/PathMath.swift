/// Pure path arithmetic on absolute POSIX paths, so rewriting a command line never touches the disk.
package enum PathMath {
    /// `path` resolved against `base` (when relative), with `.` and `..` folded away, like `path.resolve`.
    package static func resolve(_ path: String, against base: String) -> String {
        let start = path.hasPrefix("/") ? path : base + "/" + path
        var parts: [Substring] = []
        for part in start.split(separator: "/", omittingEmptySubsequences: true) {
            switch part {
            case ".": continue
            case "..": _ = parts.popLast()
            default: parts.append(part)
            }
        }
        return "/" + parts.joined(separator: "/")
    }

    /// Whether `path` is `root` or lies under it.
    package static func isUnder(_ path: String, root: String) -> Bool {
        path == root || path.hasPrefix(root.hasSuffix("/") ? root : root + "/")
    }

    /// `path` relative to `root`, "" when they are the same, or nil when `path` is outside `root`.
    package static func relative(_ path: String, to root: String) -> String? {
        guard isUnder(path, root: root) else {
            return nil
        }
        return String(path.dropFirst(root.count)).trimmingSlashes
    }
}

extension String {
    fileprivate var trimmingSlashes: String {
        String(drop(while: { $0 == "/" }))
    }
}
