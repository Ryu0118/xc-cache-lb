/// Runs the daily housekeeping now.
package struct SlotsPruneRunner: Sendable {
    private let dependencies: SlotDependencies

    /// Creates the runner over the outside world.
    package init(dependencies: SlotDependencies) {
        self.dependencies = dependencies
    }

    /// Removes the slots of deleted repositories and extra slots idle for a day.
    package func run() async throws -> SweepResult {
        let settings = try dependencies.settings()
        let housekeeper = SlotHousekeeper(
            fileManager: dependencies.fileManager, lock: dependencies.lock, git: dependencies.git, clock: dependencies.clock,
        )
        return await housekeeper.sweep(root: settings.root, configuredSlots: settings.config.slots, force: true)
    }
}
