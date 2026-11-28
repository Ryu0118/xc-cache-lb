/// The environment a command runs with. Both filters exist because an inherited variable can silently change what
/// runs, or what Xcode rebuilds.
package enum ChildEnvironment {
    /// `git rev-parse --local-env-vars`: a git hook exports some, which would aim git in the slot at the caller's
    /// repository.
    private static let gitRepositoryVariables: Set = [
        "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT",
        "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE", "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE",
        "GIT_INDEX_FILE", "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE", "GIT_PREFIX", "GIT_SHALLOW_FILE",
        "GIT_COMMON_DIR",
    ]

    /// Xcode hashes the whole environment into its build description, so a variable that differs per shell or agent
    /// session makes the next build re-plan: about 4 s on IceCubesApp, on Xcode 27.0 and 27.3 beta 2.
    private static let sessionVariables: Set = [
        "OLDPWD", "SHLVL", "_", "TERM_SESSION_ID", "ITERM_SESSION_ID", "SECURITYSESSIONID",
        "Apple_PubSub_Socket_Render", "TMUX", "TMUX_PANE", "WINDOWID", "TERM_PROGRAM", "TERM_PROGRAM_VERSION",
        "LC_TERMINAL", "LC_TERMINAL_VERSION", "XPC_FLAGS", "XPC_SERVICE_NAME", "__CFBundleIdentifier",
    ]
    private static let sessionPrefixes = ["CLAUDE_", "CLAUDECODE", "CODEX_", "CURSOR_"]

    /// `environment` without git's repository variables.
    package static func withoutGitRepository(_ environment: [String: String]) -> [String: String] {
        environment.filter { !gitRepositoryVariables.contains($0.key) }
    }

    /// The environment of a command run in a slot: the same for every worktree and agent session that builds there.
    package static func forSlotCommand(_ environment: [String: String], directory: String) -> [String: String] {
        var kept = withoutGitRepository(environment).filter { name, _ in
            !sessionVariables.contains(name) && !sessionPrefixes.contains { name.hasPrefix($0) }
        }
        kept["PWD"] = directory
        return kept
    }
}
