/// Reports who holds what right now, across every repository.
package struct StatusRunner: Sendable {
    private let dependencies: SlotDependencies

    /// Creates the runner over the outside world.
    package init(dependencies: SlotDependencies) {
        self.dependencies = dependencies
    }

    /// Every repository's slots and the machine-wide cap.
    package func run() async throws -> StatusReport {
        let settings = try dependencies.settings()
        let lock = dependencies.lock
        let describer = SlotDescriber(dependencies: dependencies)
        let housekeeper = SlotHousekeeper(
            fileManager: dependencies.fileManager, lock: lock, git: dependencies.git, clock: dependencies.clock,
        )
        let permits = SlotPaths.permitsDirectory(root: settings.root)
        var repositories: [RepositorySlots] = []
        for directory in housekeeper.repositoryDirectories(in: settings.root) {
            await repositories.append(describer.describe(directory: directory, sizes: false))
        }
        return StatusReport(
            root: settings.root,
            permits: PermitStatus(
                max: settings.config.maxConcurrent,
                holders: lock.permitHolders(in: permits, max: settings.config.maxConcurrent).map(describer.holder),
            ),
            repositories: repositories,
        )
    }
}
