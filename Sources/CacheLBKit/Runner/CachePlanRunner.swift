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
        let secondsPerFile = Self.secondsPerFile(candidates.map(\.record))
        return PlanReport(
            build: build.parsed.key.description,
            actions: build.parsed.actions.sorted(),
            worktree: build.repository.worktree,
            options: ranked.map { Self.describe($0, busy: busy, chosen: $0 == first, secondsPerFile: secondsPerFile) },
        )
    }

    /// How long the largest recorded build took per source file it compiled: the nearest to a cold build there is.
    private static func secondsPerFile(_ records: [CandidateRecord]) -> Double? {
        guard let largest = records.max(by: { $0.compiledFiles < $1.compiledFiles }), largest.compiledFiles > 0 else {
            return nil
        }
        return largest.buildMilliseconds / 1000 / Double(largest.compiledFiles)
    }

    private static func describe(_ option: RankedOption, busy: Set<Int>, chosen: Bool, secondsPerFile: Double?) -> PlanOption {
        PlanOption(
            slot: option.slot,
            busy: busy.contains(option.slot),
            candidate: option.candidate?.id,
            candidateWorktree: option.candidate?.worktree,
            estimatedFiles: option.cost.rounded(),
            totalFiles: option.estimate.total,
            estimatedSeconds: secondsPerFile.map { ($0 * option.cost).rounded() },
            changedFiles: option.estimate.changedFiles,
            chosen: chosen,
        )
    }
}
