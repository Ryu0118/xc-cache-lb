import FileManagerProtocol
import XcslotKit

/// Puts a candidate into a slot's directory, or empties the slot's build data for a cold start. Only the three
/// pieces a build changes are replaced; the slot's lock and `.git` link stay where they are.
package struct SlotRestorer: Sendable {
    private let layout: LBLayout
    private let store: CandidateStore
    private let fileManager: any FileManagerProtocol
    private let cloner: any Cloning

    package init(layout: LBLayout, store: CandidateStore, fileManager: some FileManagerProtocol, cloner: some Cloning) {
        self.layout = layout
        self.store = store
        self.fileManager = fileManager
        self.cloner = cloner
    }

    /// Replaces the slot's checkout, DerivedData and state with clones of the candidate's. The candidate is never
    /// written to, which is what keeps it available to every later build.
    package func restore(_ id: String, into slot: SlotPaths) throws {
        let folder = layout.candidate(id)
        try fileManager.createDirectory(atPath: slot.directory, withIntermediateDirectories: true)
        let incoming = [
            (folder.source, slot.source), (folder.derivedData, slot.derivedData), (folder.state, slot.state),
        ].filter { fileManager.fileExists(atPath: $0.0) }
        let staged = incoming.map { ($0.0, $0.1, $0.1 + ".incoming") }
        for (from, _, temporary) in staged {
            store.discard(temporary)
            try cloner.clone(from: from, to: temporary)
        }
        for piece in [slot.source, slot.derivedData, slot.state] {
            store.discard(piece)
        }
        for (_, target, temporary) in staged {
            try fileManager.moveItem(atPath: temporary, toPath: target)
        }
    }

    /// Empties the slot's build data, so the next build starts from nothing. The checkout stays: it is the slot's
    /// git worktree and costs nothing to keep.
    package func empty(_ slot: SlotPaths) {
        store.discard(slot.derivedData)
        store.discard(slot.state)
    }
}
