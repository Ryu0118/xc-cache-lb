import XcslotKit

/// Applies the storage policy now.
package struct CachePruneRunner: Sendable {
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

    /// Removes what the policy says to, or only reports it with `dryRun`.
    package func run(from: String?, dryRun: Bool, sweep: Bool = false) async throws -> PruneReport {
        if sweep, dryRun {
            throw XcslotError(.usageError, "--sweep cannot be combined with --dry-run", hint: "Run `xc-cache-lb prune --sweep` to sweep, or `prune --dry-run` to see this repository's plan")
        }
        let swept = sweep ? await CacheSweeper(dependencies: dependencies, settings: settings, cloner: cloner).sweep(force: true) : CacheSweepResult()
        let context = try await RepositoryContext.resolve(from: from, dependencies: dependencies, settings: settings)
        let policy = try settings.policy(project: ConfigLoader(fileManager: dependencies.fileManager).loadProject(worktree: context.repository.worktree).cacheStorage)
        let parts = ExecutionParts(dependencies: dependencies, settings: settings, policy: policy, space: space, cloner: cloner, layout: context.layout)
        let evictions = dryRun ? parts.pruner.plan() : parts.pruner.prune()
        return PruneReport(
            dryRun: dryRun, removed: evictions.map { "\($0.id) (\($0.reason.rawValue))" },
            sweptRepositories: swept.repositories, sweptSlots: swept.slots,
        )
    }
}
