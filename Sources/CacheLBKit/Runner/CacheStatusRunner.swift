import Foundation
import XcslotKit

/// Shows the repository's slots, saved candidates and what pruning would do.
package struct CacheStatusRunner: Sendable {
    private let dependencies: SlotDependencies
    private let settings: CacheLBSettings
    private let space: any FreeSpaceReading
    private let cloner: any Cloning

    package init(dependencies: SlotDependencies, settings: CacheLBSettings, space: some FreeSpaceReading, cloner: some Cloning) {
        self.dependencies = dependencies
        self.settings = settings
        self.space = space
        self.cloner = cloner
    }

    /// The report for the repository of `from`, or of the current directory.
    package func run(from: String?) async throws -> CacheStatusReport {
        let context = try await RepositoryContext.resolve(from: from, dependencies: dependencies, settings: settings)
        let policy = try settings.policy(project: ConfigLoader(fileManager: dependencies.fileManager).loadProject(worktree: context.repository.worktree).cacheStorage)
        let parts = ExecutionParts(dependencies: dependencies, settings: settings, policy: policy, space: space, cloner: cloner, layout: context.layout)
        let planner = EvictionPlanner(policy: policy, now: dependencies.clock.now())
        let records = parts.store.all().map(\.record).sorted { $0.createdAt > $1.createdAt }
        return CacheStatusReport(
            repository: context.repository.main,
            directory: context.repository.directory,
            slots: context.layout.slots(count: settings.slots).map { slot(parts, $0) },
            candidates: records.map { info($0, among: records, parts: parts, planner: planner) },
            maxCandidates: policy.maxCandidates,
            pending: parts.pruner.plan().map { "\($0.id) (\($0.reason.rawValue))" },
        )
    }

    private func slot(_ parts: ExecutionParts, _ paths: SlotPaths) -> LBSlotInfo {
        let holder = dependencies.lock.holder(of: paths.lock)
        return LBSlotInfo(
            number: paths.number,
            path: paths.directory,
            busy: holder != nil,
            holder: holder.map { "\($0.label), pid \($0.pid)" },
            holds: parts.residency.read(at: parts.layout.residency(of: paths)).intact,
        )
    }

    private func info(_ record: CandidateRecord, among records: [CandidateRecord], parts: ExecutionParts, planner: EvictionPlanner) -> CandidateInfo {
        CandidateInfo(
            id: record.id, slot: record.slot, worktree: record.worktree, head: record.head,
            builds: record.keys.map(\.description).sorted(),
            created: Self.iso(record.createdAt), lastPicked: Self.iso(record.lastPickedAt),
            hits: record.hits, value: (planner.value(of: record, among: records) * 100).rounded() / 100, inUse: parts.leases.isHeld(record.id),
        )
    }

    private static func iso(_ milliseconds: Double) -> String {
        ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: milliseconds / 1000))
    }
}
