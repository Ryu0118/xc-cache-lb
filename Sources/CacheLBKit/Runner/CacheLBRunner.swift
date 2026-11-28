import FileManagerProtocol
import Foundation
import XcslotKit

/// Builds with the cache that suits the build: takes the free slot and saved candidate that leave the least to do,
/// restores the candidate into the slot, runs xcodebuild there, and saves a successful result as a new candidate.
/// The wrapped command's exit status is the outcome.
package struct CacheLBRunner: Sendable {
    private let dependencies: SlotDependencies
    private let settings: CacheLBSettings
    private let space: any FreeSpaceReading
    private let cloner: any Cloning

    /// Creates a runner over the outside world and its settings.
    package init(dependencies: SlotDependencies, settings: CacheLBSettings, space: some FreeSpaceReading, cloner: some Cloning) {
        self.dependencies = dependencies
        self.settings = settings
        self.space = space
        self.cloner = cloner
    }

    /// Runs the request and returns the wrapped command's exit status (128 + n when signal n ended it).
    package func run(_ request: SlotRunRequest) async throws -> Int32 {
        guard !request.arguments.isEmpty else {
            throw XcslotError(.usageError, "No xcodebuild arguments given", hint: "xc-cache-lb xcodebuild -scheme App build")
        }
        // Takes no project: nothing to cache, and no slot to wait for.
        if XcodebuildKind.needsNoProject(request.arguments) {
            return try await SlotRunner(dependencies: dependencies).run(request)
        }
        if dependencies.environment.variables["XCSLOT_DERIVED_DATA"] != nil {
            throw XcslotError(
                .usageError,
                "xc-cache-lb was started inside a slot build",
                hint: "A build script already running in a slot should call xcodebuild directly with $XCSLOT_DERIVED_DATA",
            )
        }
        let build = try await BuildPreparer(dependencies: dependencies, settings: settings).prepare(request)
        return try await BuildExecution(build: build, request: request, parts: parts(for: build)).run()
    }

    private func parts(for build: PreparedBuild) -> ExecutionParts {
        ExecutionParts(
            dependencies: dependencies, settings: settings, policy: settings.policy(project: build.project.cacheStorage),
            space: space, cloner: cloner, layout: LBLayout(repository: build.repository),
        )
    }
}
