/// The directory a command runs in and the worktree paths its arguments name, relative to the repository root, so
/// the project's prepare steps run only for a command that touches them.
enum TouchedPaths {
    /// The paths relative to `worktree`; "." is the repository root.
    static func of(directory: String, worktree: String, arguments: [String]) -> [String] {
        let candidates = arguments.flatMap { argument -> [String] in
            let afterEquals = argument.firstIndex(of: "=").map { String(argument[argument.index(after: $0)...]) } ?? argument
            return [argument, afterEquals]
        }
        .filter { $0.contains("/") }
        .compactMap { inside(PathMath.resolve($0, against: directory), worktree: worktree) }
        // A directory that cannot be placed counts as the root, so the project's steps still run.
        return [inside(directory, worktree: worktree) ?? "."] + candidates
    }

    private static func inside(_ path: String, worktree: String) -> String? {
        PathMath.relative(path, to: worktree).map { $0.isEmpty ? "." : $0 }
    }
}
