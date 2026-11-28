import Foundation

/// Builds in a warm slot: syncs the worktree into a free slot, runs the command there with the slot's build data, and
/// hands the results back. The wrapped command's exit status is the outcome.
package struct SlotRunner: Sendable {
    private let dependencies: SlotDependencies

    /// Creates the runner over the outside world.
    package init(dependencies: SlotDependencies) {
        self.dependencies = dependencies
    }

    /// Runs the request and returns the wrapped command's exit status (128 + n when signal n ended it).
    package func run(_ request: SlotRunRequest) async throws -> Int32 {
        guard !request.arguments.isEmpty else {
            throw XcslotError(
                .usageError,
                "No \(request.wrapped == .run ? "command" : "xcodebuild arguments") given",
                hint: request.wrapped == .run ? "xcslot run -- swift build" : "xcslot xcodebuild -scheme App build",
            )
        }
        let environment = dependencies.environment
        let given = request.from.map { PathMath.resolve($0, against: environment.currentDirectory) } ?? environment.currentDirectory
        // git reports the worktree by its real path; a symlinked spelling of `from` would point outside it.
        let directory = RealPath.of(given)
        if let inPlace = try await runWithoutSlot(request, directory: directory) {
            return inPlace
        }
        return try await runInSlot(request, directory: directory)
    }

    /// A command that needs no slot: one started inside a slot already, or an xcodebuild that touches no project.
    private func runWithoutSlot(_ request: SlotRunRequest, directory: String) async throws -> Int32? {
        let launcher = ChildLauncher(dependencies: dependencies)
        // Inside a slot already (a script run by `xcslot run` that builds): use that slot, take no second one.
        if let outer = dependencies.environment.variables["XCSLOT_DERIVED_DATA"] {
            let nested = request.wrapped == .xcodebuild
                && !request.arguments.contains("-derivedDataPath")
                && !XcodebuildOptions.needsNoProject(request.arguments)
            let argv = nested ? request.command + ["-derivedDataPath", outer] : request.command
            return try await launcher.run(.init(argv: argv, directory: directory))
        }
        if request.wrapped == .xcodebuild, XcodebuildOptions.needsNoProject(request.arguments) {
            return try await launcher.run(.init(argv: request.command, directory: directory))
        }
        return nil
    }

    private func runInSlot(_ request: SlotRunRequest, directory: String) async throws -> Int32 {
        let settings = try dependencies.settings()
        let repository = try await RepositoryResolver(git: dependencies.git).resolve(from: directory, slotsRoot: settings.root)
        let loader = ConfigLoader(fileManager: dependencies.fileManager)
        let project = try loader.loadProject(worktree: repository.worktree)
        let head = try await RepositoryResolver(git: dependencies.git).head(of: repository.worktree)

        try dependencies.fileManager.createDirectory(atPath: settings.root, withIntermediateDirectories: true)
        let lock = dependencies.lock
        _ = await housekeeper(lock).sweep(root: settings.root, configuredSlots: settings.config.slots)

        let command = request.command
        let label = "\(command.prefix(6).joined(separator: " ").prefix(80)) (\(repository.worktree))"
        let wait = waitPolicy(request, settings: settings)
        let acquirer = SlotAcquirer(
            git: dependencies.git, fileManager: dependencies.fileManager, lock: lock,
            clock: dependencies.clock, reporter: dependencies.reporter,
        )
        let slot = try await acquirer.acquireSlot(
            repository: repository, head: head, count: request.slots ?? settings.config.slots, label: label, wait: wait,
        )
        let session = SlotSession(
            dependencies: dependencies, request: request, repository: repository, slot: slot,
            directory: directory, project: project, settings: settings,
        )
        do {
            let code = try await session.run(head: head, label: label, wait: wait, acquirer: acquirer)
            lock.unlock(slot.lock)
            return code
        } catch {
            lock.unlock(slot.lock)
            throw error
        }
    }

    private func housekeeper(_ lock: DirectoryLock) -> SlotHousekeeper {
        SlotHousekeeper(fileManager: dependencies.fileManager, lock: lock, git: dependencies.git, clock: dependencies.clock)
    }

    private func waitPolicy(_ request: SlotRunRequest, settings: RunnerSettings) -> WaitPolicy {
        let seconds: Int = switch request.wait {
        case .never: 0
        case let .seconds(value): value
        case nil: settings.config.waitSeconds
        }
        return WaitPolicy(milliseconds: Double(seconds) * 1000, startedAt: dependencies.clock.now())
    }
}
