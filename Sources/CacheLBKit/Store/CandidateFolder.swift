import XcslotKit

/// Where one candidate's files are. Its three pieces are exactly what a slot's directory holds besides the lock.
package struct CandidateFolder: Equatable, Sendable {
    /// The candidate's folder.
    package let directory: String
    /// Its record.
    package let meta: String
    /// Its build inputs.
    package let manifest: String
    /// The slot's checkout as it was.
    package let source: String
    /// The slot's DerivedData as it was.
    package let derivedData: String
    /// The slot's mirror state as it was.
    package let state: String
    /// The leases of builds that started from it.
    package let leases: String

    package init(directory: String) {
        self.directory = directory
        meta = directory.appending("meta.json")
        manifest = directory.appending("manifest.json")
        source = directory.appending("src")
        derivedData = directory.appending("DerivedData")
        state = directory.appending("state.json")
        leases = directory.appending("leases")
    }
}

/// Where xc-cache-lb keeps what it adds to a repository's folder, next to the slots.
package struct LBLayout: Sendable {
    /// The repository's folder under the root.
    package let repository: Repository

    package init(repository: Repository) {
        self.repository = repository
    }

    /// The saved candidates.
    package var candidates: String {
        repository.directory.appending("candidates")
    }

    /// Folders waiting to be deleted: moving one here is instant, deleting it is not.
    package var trash: String {
        repository.directory.appending("trash")
    }

    /// What builds taught about the repository's graph.
    package var knowledge: String {
        repository.directory.appending("knowledge.json")
    }

    /// Content ids remembered by size and mtime, so unchanged files are not read again.
    package var manifestMemo: String {
        repository.directory.appending("manifest-memo.json")
    }

    /// Held while candidates are being pruned.
    package var pruneLock: String {
        repository.directory.appending("prune.lock")
    }

    /// The folder of candidate `id`.
    package func candidate(_ id: String) -> CandidateFolder {
        CandidateFolder(directory: candidates.appending(id))
    }

    /// The record of what a slot's directory holds.
    package func residency(of slot: SlotPaths) -> String {
        slot.directory.appending("residency.json")
    }

    /// The slots of the repository, from 1.
    package func slots(count: Int) -> [SlotPaths] {
        (1 ... max(count, 1)).map { SlotPaths(repositoryDirectory: repository.directory, number: $0) }
    }
}
