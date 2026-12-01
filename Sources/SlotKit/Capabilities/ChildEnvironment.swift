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
        "AI_AGENT", "LaunchInstanceID", "MISE_SHELL",
    ]
    /// Agents, terminals, multiplexers and shell hooks that put a pane, surface, socket or pid into the environment.
    /// On Xcode 27.2, changing the value of any one variable (not only these)
    /// made the next build plan again, so every caller must reach Xcode with the same set.
    private static let sessionPrefixes = [
        "CLAUDE_", "CLAUDECODE", "CODEX_", "CURSOR_", "GHOSTTY_", "HERDR_", "ZENO_", "WEZTERM_", "KITTY_",
        "ALACRITTY_", "VSCODE_", "ZELLIJ", "WARP_", "__MISE_",
    ]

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
