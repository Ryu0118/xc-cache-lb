import XcslotKit

/// Explains how a build started now would choose its cache, without taking a slot or changing anything.
package struct CachePlanRunner: Sendable {
    private let dependencies: SlotDependencies
    private let settings: CacheLBSettings
    private let cloner: any Cloning

    package init(dependencies: SlotDependencies, settings: CacheLBSettings, cloner: some Cloning) {
        self.dependencies = dependencies
        self.settings = settings
        self.cloner = cloner
    }

    /// The ranked options for `request`.
    package func run(_ request: SlotRunRequest) async throws -> PlanReport {
        let build = try await BuildPreparer(dependencies: dependencies, settings: settings).prepare(request)
        let layout = LBLayout(repository: build.repository)
        let store = CandidateStore(layout: layout, fileManager: dependencies.fileManager, cloner: cloner)
        let knowledge = KnowledgeStore(fileManager: dependencies.fileManager).read(at: layout.knowledge)
        let slots = layout.slots(count: request.slots ?? settings.slots)
        let candidates = store.all()
        let free = slots.map { slot in FreeSlot(number: slot.number, occupancy: candidates.filter { $0.record.slot == slot.number }.count) }
        let busy = Set(slots.filter { dependencies.lock.holder(of: $0.lock) != nil }.map(\.number))
        let ranked = CandidateSelector(knowledge: knowledge).rank(build.selection, slots: free, candidates: candidates)
        let first = ranked.first { !busy.contains($0.slot) }
        return PlanReport(
            build: build.parsed.key.description,
            actions: build.parsed.actions.sorted(),
            worktree: build.repository.worktree,
            options: ranked.map { option in
                PlanOption(
                    slot: option.slot, busy: busy.contains(option.slot), candidate: option.candidate?.id,
                    candidateWorktree: option.candidate?.worktree, estimatedFiles: option.cost.rounded(),
                    totalFiles: option.estimate.total, changedFiles: option.estimate.changedFiles, chosen: option == first,
                )
            },
        )
    }
}
