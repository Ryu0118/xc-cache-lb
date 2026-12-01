import FileManagerProtocol
import Foundation

/// Mirrors a worktree into a slot's checkout. Only files whose content differs are rewritten, so every other file
/// keeps its mtime, and with it the build record that makes the next build incremental.
package struct TreeMirror: Sendable {
    private let git: any GitRunning
    private let fileManager: any FileManagerProtocol

    /// Creates a mirror that asks `git` which files exist and uses `fileManager` to copy them.
    package init(git: some GitRunning, fileManager: some FileManagerProtocol) {
        self.git = git
        self.fileManager = fileManager
    }

    /// Mirrors `top` at commit `head` into `slotSource`, updating `state` to describe both sides.
    package func sync(
        top: String,
        head: String,
        slotSource: String,
        state: inout SlotState,
        includeIgnored: [String],
    ) async throws -> SyncResult {
        do {
            // Moves HEAD and the index only, so build scripts that ask git for the commit see the worktree's.
            _ = try await git.output(["reset", "-q", "--mixed", head], in: slotSource)
            let lister = TreeLister(git: git, fileManager: fileManager)
            let listed = try await lister.list(top: top, includeIgnored: includeIgnored)
            let inSlot = try await lister.listSlot(slotSource)
            let operations = MirrorOperations(fileManager: fileManager)
            let plan = try MirrorPlan(top: top, listed: listed, operations: operations)
            if try plan.hasCaseClash(slotSource: slotSource, reader: operations.reader) {
                throw plan.caseClashError()
            }
            let mirror = MirrorRun(plan: plan, slotSource: slotSource, operations: operations)
            let removed = try mirror.removeStale(inSlot: TreeLister.entriesOnly(inSlot) + state.files.keys)
            let (files, changed) = try mirror.copyChanged(previous: state.files)
            state.files = files
            state.head = head
            state.source = top
            return SyncResult(files: files.count, changed: changed, removed: removed)
        } catch let error as XcslotError {
            throw error
        } catch {
            throw XcslotError(.syncFailed, "Could not mirror \(top) into the slot: \(error.localizedDescription)")
        }
    }
}
