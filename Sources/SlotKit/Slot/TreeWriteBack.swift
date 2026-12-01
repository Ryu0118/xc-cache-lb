import FileManagerProtocol
import Foundation

/// A command in a slot writes into the slot: recorded snapshot references, an updated Package.resolved, linter fixes.
/// This returns them to the worktree the agent is looking at.
package struct TreeWriteBack: Sendable {
    private let git: any GitRunning
    private let fileManager: any FileManagerProtocol

    /// Creates a write-back that lists the slot through `git`.
    package init(git: some GitRunning, fileManager: some FileManagerProtocol) {
        self.git = git
        self.fileManager = fileManager
    }

    /// Copies files the command changed in `slotSource` to the worktree recorded in `state`.
    package func returnChanges(slotSource: String, state: inout SlotState) async throws -> WriteBackResult {
        guard let top = state.source else {
            return WriteBackResult(returned: [], conflicts: [])
        }
        let listed = try await TreeLister(git: git, fileManager: fileManager).listSlot(slotSource)
        let operations = MirrorOperations(fileManager: fileManager)
        var returned: [String] = []
        var conflicts: [String] = []
        do {
            for path in TreeLister.entriesOnly(listed) {
                switch try consider(path, top: top, slotSource: slotSource, state: &state, operations: operations) {
                case .returned: returned.append(path)
                case .conflict: conflicts.append(path)
                case .untouched: continue
                }
            }
        } catch {
            throw XcslotError(.syncFailed, "Could not return files to \(top): \(error.localizedDescription)")
        }
        return WriteBackResult(returned: returned, conflicts: conflicts)
    }

    private enum Decision {
        case returned, conflict, untouched
    }

    private func consider(
        _ path: String,
        top: String,
        slotSource: String,
        state: inout SlotState,
        operations: MirrorOperations,
    ) throws -> Decision {
        let reader = operations.reader
        guard let inSlot = try reader.entry(at: slotSource.appending(path)), inSlot.kind != .directory else {
            return .untouched
        }
        let before = state.files[path]
        if let before, before.destination == inSlot.stamp {
            return .untouched
        }
        let inTree = try reader.entry(at: top.appending(path))
        // The worktree's copy must still be the one that was synced; an edit made during the build wins.
        let worktreeMoved = before.map { $0.source != inTree?.stamp } ?? (inTree != nil)
        if worktreeMoved {
            return .conflict
        }
        let from = slotSource.appending(path)
        let to = top.appending(path)
        let needsCopy = try inTree == nil
            || !operations.sameContent(source: from, entry: inSlot, destination: to)
            || inTree?.permissions != inSlot.permissions
        if needsCopy {
            try fileManager.createDirectory(atPath: to.parentPath, withIntermediateDirectories: true)
            try operations.copy(source: from, entry: inSlot, destination: to)
        }
        if let now = try reader.entry(at: to) {
            state.files[path] = FileMirror(source: now.stamp, destination: inSlot.stamp)
        }
        return needsCopy ? .returned : .untouched
    }
}
