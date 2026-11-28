/// What returning a command's own writes to the worktree did.
package struct WriteBackResult: Equatable, Sendable {
    /// Files the command wrote in the slot's source tree, now copied to the worktree.
    package let returned: [String]
    /// Files both the command and someone in the worktree changed; the worktree's copy is left alone.
    package let conflicts: [String]

    package init(returned: [String], conflicts: [String]) {
        self.returned = returned
        self.conflicts = conflicts
    }
}
