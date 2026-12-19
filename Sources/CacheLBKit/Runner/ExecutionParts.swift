import FileManagerProtocol
import SlotKit

/// The collaborators one build is made of, all built from the same dependencies and layout.
struct ExecutionParts: Sendable {
    let dependencies: SlotDependencies
    let settings: CacheLBSettings
    let policy: StoragePolicy
    let space: any FreeSpaceReading
    let cloner: any Cloning
    let layout: LBLayout

    var store: CandidateStore {
        CandidateStore(layout: layout, fileManager: dependencies.fileManager, cloner: cloner)
    }

    var leases: CandidateLeases {
        CandidateLeases(lock: dependencies.lock, layout: layout, fileManager: dependencies.fileManager)
    }

    var restorer: SlotRestorer {
        SlotRestorer(layout: layout, store: store, fileManager: dependencies.fileManager, cloner: cloner)
    }

    var pruner: CandidatePruner {
        CandidatePruner(
            layout: layout, store: store, leases: leases, residency: residency, lock: dependencies.lock, space: space,
            clock: dependencies.clock, policy: policy,
        )
    }

    var chooser: SlotChooser {
        SlotChooser(
            layout: layout, store: store, leases: leases, lock: dependencies.lock, clock: dependencies.clock,
            reporter: dependencies.reporter, fileManager: dependencies.fileManager,
        )
    }

    var residency: ResidencyStore {
        ResidencyStore(fileManager: dependencies.fileManager)
    }

    var knowledge: KnowledgeStore {
        KnowledgeStore(fileManager: dependencies.fileManager)
    }
}
