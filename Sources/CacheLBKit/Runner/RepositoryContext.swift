import XcslotKit

/// The repository a command was started in and where its candidates live.
package struct RepositoryContext: Sendable {
    /// The repository.
    package let repository: Repository
    /// Its layout.
    package let layout: LBLayout

    /// Finds the repository of `from`, or of the current directory.
    package static func resolve(from: String?, dependencies: SlotDependencies, settings: CacheLBSettings) async throws -> RepositoryContext {
        let environment = dependencies.environment
        let given = from.map { PathMath.resolve($0, against: environment.currentDirectory) } ?? environment.currentDirectory
        let repository = try await RepositoryResolver(git: dependencies.git).resolve(from: RealPath.of(given), slotsRoot: settings.root)
        return RepositoryContext(repository: repository, layout: LBLayout(repository: repository))
    }
}
