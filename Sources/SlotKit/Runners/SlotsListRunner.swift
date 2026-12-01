/// Lists the slots of the repository you are in.
package struct SlotsListRunner: Sendable {
    private let dependencies: SlotDependencies

    /// Creates the runner over the outside world.
    package init(dependencies: SlotDependencies) {
        self.dependencies = dependencies
    }

    /// The slots of the repository `from` (or the current directory) belongs to; `sizes` measures each on disk.
    package func run(from: String?, sizes: Bool) async throws -> RepositorySlots {
        let settings = try dependencies.settings()
        let directory = from.map { PathMath.resolve($0, against: dependencies.environment.currentDirectory) }
            ?? dependencies.environment.currentDirectory
        let repository = try await RepositoryResolver(git: dependencies.git).resolve(from: directory, slotsRoot: settings.root)
        return await SlotDescriber(dependencies: dependencies)
            .describe(directory: repository.directory, repository: repository.main, sizes: sizes)
    }
}
