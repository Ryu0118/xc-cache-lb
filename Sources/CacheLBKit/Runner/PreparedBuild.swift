import FileManagerProtocol
import Foundation
import XcslotKit

/// Everything a build is decided by before any slot is taken: where it runs, what it builds and what it is made of.
package struct PreparedBuild: Sendable {
    /// The worktree and the repository it belongs to.
    package let repository: Repository
    /// The directory the command was started in.
    package let directory: String
    /// The commit of the worktree.
    package let head: String
    /// The repository's `.xcslot.json`.
    package let project: ProjectConfig
    /// What the build produces.
    package let parsed: ParsedBuild
    /// The build inputs, uncommitted changes included.
    package let manifest: InputManifest

    /// The request the selector works on.
    package var selection: SelectionRequest {
        SelectionRequest(key: parsed.key, actions: parsed.actions, worktree: repository.worktree, manifest: manifest)
    }
}

/// Works out a `PreparedBuild` from a request. It takes no lock and changes nothing on disk.
package struct BuildPreparer: Sendable {
    private let dependencies: SlotDependencies
    private let settings: CacheLBSettings

    package init(dependencies: SlotDependencies, settings: CacheLBSettings) {
        self.dependencies = dependencies
        self.settings = settings
    }

    /// Prepares `request`.
    package func prepare(_ request: SlotRunRequest) async throws -> PreparedBuild {
        let environment = dependencies.environment
        let given = request.from.map { PathMath.resolve($0, against: environment.currentDirectory) } ?? environment.currentDirectory
        // git reports the worktree by its real path; a symlinked spelling of `from` would point outside it.
        let directory = RealPath.of(given)
        let resolver = RepositoryResolver(git: dependencies.git)
        let repository = try await resolver.resolve(from: directory, slotsRoot: settings.root)
        let project = try ConfigLoader(fileManager: dependencies.fileManager).loadProject(worktree: repository.worktree)
        let head = try await resolver.head(of: repository.worktree)
        var parsed = BuildRequestParser(currentDirectory: directory, worktree: repository.worktree).parse(request.arguments)
        parsed.key.toolchain = try await ToolchainProbe(tools: dependencies.tools, variables: environment.variables).fingerprint(in: directory)
        let manifest = try await ManifestBuilder(
            git: dependencies.git, fileManager: dependencies.fileManager, memoPath: LBLayout(repository: repository).manifestMemo,
        )
        .build(worktree: repository.worktree, includeIgnored: project.includeIgnored)
        return PreparedBuild(repository: repository, directory: directory, head: head, project: project, parsed: parsed, manifest: manifest)
    }
}
