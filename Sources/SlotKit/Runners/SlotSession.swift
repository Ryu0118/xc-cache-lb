import Foundation

/// One command's time in one slot it holds: sync, prepare, run, write back, hand out. The caller takes the slot and
/// releases it; the session never leaves a lock behind except the build permit it releases itself.
package struct SlotSession {
    let dependencies: SlotDependencies
    let request: SlotRunRequest
    let repository: Repository
    let slot: SlotPaths
    let directory: String
    let project: ProjectConfig
    let settings: RunnerSettings

    /// A session for `request`, run from `directory` in `slot`, which the caller holds.
    package init(
        dependencies: SlotDependencies,
        request: SlotRunRequest,
        repository: Repository,
        slot: SlotPaths,
        directory: String,
        project: ProjectConfig,
        settings: RunnerSettings,
    ) {
        self.dependencies = dependencies
        self.request = request
        self.repository = repository
        self.slot = slot
        self.directory = directory
        self.project = project
        self.settings = settings
    }

    private var states: SlotStateStore {
        SlotStateStore(fileManager: dependencies.fileManager)
    }

    /// Runs the command in the slot and returns its exit status.
    package func run(head: String, label: String, wait: WaitPolicy, acquirer: SlotAcquirer) async throws -> Int32 {
        var state = states.read(at: slot.state)
        _ = try await acquirer.ensureCheckout(repository: repository, slot: slot, head: head)
        try await sync(head: head, state: &state)

        let mapper = PathMapper(slotSource: slot.source, worktree: repository.worktree) { [fileManager = dependencies.fileManager] in
            fileManager.fileExists(atPath: $0)
        }
        try await prepare(mapper: mapper, state: &state)

        let places = ArgumentPlaces(
            currentDirectory: directory, worktree: repository.worktree,
            slotSource: slot.source, slotDerivedData: slot.derivedData,
        )
        let rewritten = request.wrapped == .xcodebuild ? ArgumentRewriter(places).rewrite(request.arguments) : nil
        let runDirectory = try prepareRunDirectory(rewritten)
        let logPath = try makeLogPath()
        let asked = askedProducts(rewritten)
        // Checked before the build, so a folder that cannot take the products never turns a good build into a failure.
        if request.productsTo != nil, let asked {
            try handOut.checkDestination(asked)
        }

        let started = dependencies.clock.now()
        let code = try await runUnderPermit(
            rewritten: rewritten, directory: runDirectory, mapper: mapper, logPath: logPath, label: label, wait: wait, acquirer: acquirer,
        )
        let back = try await TreeWriteBack(git: dependencies.git, fileManager: dependencies.fileManager)
            .returnChanges(slotSource: slot.source, state: &state)
        report(back)
        state.usedAt = dependencies.clock.now()
        try states.write(state, at: slot.state)

        var products = "\(slot.derivedData.appending("Build", "Products")) (valid until the next build in slot \(slot.number))"
        if code == 0 {
            products = try await placement.place(
                asked: asked, productsToGiven: request.productsTo != nil, rewritten: rewritten, conflicts: back.conflicts,
            )
        }
        let elapsed = seconds(dependencies.clock.now() - started)
        let productsPart = request.wrapped == .xcodebuild ? "products: \(products); " : ""
        dependencies.reporter.note(
            "slot \(slot.number): \(request.command[0]) exited \(code) after \(elapsed)s; \(productsPart)log: \(logPath)",
        )
        return code
    }

    private var handOut: ProductsHandOut {
        ProductsHandOut(fileManager: dependencies.fileManager, tools: dependencies.tools)
    }

    private var placement: ProductsPlacement {
        ProductsPlacement(dependencies: dependencies, repository: repository, slot: slot, dsym: request.dsym, tools: handOut)
    }

    private func sync(head: String, state: inout SlotState) async throws {
        let started = dependencies.clock.now()
        let result = try await TreeMirror(git: dependencies.git, fileManager: dependencies.fileManager).sync(
            top: repository.worktree, head: head, slotSource: slot.source, state: &state, includeIgnored: project.includeIgnored,
        )
        dependencies.reporter.note(
            "slot \(slot.number): synced \(result.changed + result.removed) changed files in \(seconds(dependencies.clock.now() - started))s",
        )
        state.usedAt = dependencies.clock.now()
        try states.write(state, at: slot.state)
    }

    private func prepare(mapper: PathMapper, state: inout SlotState) async throws {
        let touched = TouchedPaths.of(directory: directory, worktree: repository.worktree, arguments: request.arguments)
        let steps = try await PrepareStepPlanner(git: dependencies.git, fileManager: dependencies.fileManager)
            .steps(slotSource: slot.source, config: project, touched: touched)
        let launcher = ChildLauncher(dependencies: dependencies)
        let runner = PrepareRunner(fileManager: dependencies.fileManager, reporter: dependencies.reporter)
        do {
            _ = try await runner.run(steps, state: &state) { argv, stepDirectory in
                try await launcher.run(.init(argv: argv, directory: stepDirectory, mapper: mapper, standardOutputTo: .standardError))
            }
        } catch {
            try? states.write(state, at: slot.state)
            throw error
        }
        try states.write(state, at: slot.state)
    }

    private func prepareRunDirectory(_ rewritten: RewrittenArguments?) throws -> String {
        let relative = PathMath.relative(directory, to: repository.worktree) ?? ""
        let target = rewritten?.directory ?? (relative.isEmpty ? slot.source : slot.source.appending(relative))
        try dependencies.fileManager.createDirectory(atPath: target, withIntermediateDirectories: true)
        return target
    }

    private func makeLogPath() throws -> String {
        try dependencies.fileManager.createDirectory(atPath: repository.logsDirectory, withIntermediateDirectories: true)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let stamp = formatter.string(from: Date(timeIntervalSince1970: dependencies.clock.now() / 1000)).replacingOccurrences(of: ":", with: "-")
        return repository.logsDirectory.appending("\(stamp)-slot\(slot.number).log")
    }

    private func askedProducts(_ rewritten: RewrittenArguments?) -> String? {
        if let productsTo = request.productsTo {
            return PathMath.resolve(productsTo, against: dependencies.environment.currentDirectory)
        }
        return rewritten?.derivedDataAsked.map { $0.appending("Build", "Products") }
    }

    /// Slots asked for on the command line must be able to build at once, or the extra ones only wait.
    private func runUnderPermit(
        rewritten: RewrittenArguments?,
        directory: String,
        mapper: PathMapper,
        logPath: String,
        label: String,
        wait: WaitPolicy,
        acquirer: SlotAcquirer,
    ) async throws -> Int32 {
        let cap = max(settings.config.maxConcurrent, request.slots ?? 0)
        let permit = try await acquirer.acquirePermit(root: settings.root, max: cap, label: label, wait: wait)
        defer { dependencies.lock.unlock(permit) }
        var environment = ["XCSLOT_DERIVED_DATA": slot.derivedData, "XCSLOT_SLOT_DIR": slot.source]
        // Left out for xcodebuild: a value that differs per worktree would make every hand-off re-plan the build.
        if request.wrapped == .run {
            environment["XCSLOT_WORKTREE"] = repository.worktree
        }
        let argv = rewritten.map { ["xcodebuild"] + $0.arguments } ?? request.command
        return try await ChildLauncher(dependencies: dependencies).run(
            .init(argv: argv, directory: directory, environment: environment, mapper: mapper, logPath: logPath),
        )
    }

    private func report(_ back: WriteBackResult) {
        if !back.returned.isEmpty {
            dependencies.reporter.note("returned \(back.returned.count) files the command wrote: \(back.returned.joined(separator: ", "))")
        }
        if !back.conflicts.isEmpty {
            dependencies.reporter.note("left alone, changed both by the command and in the worktree: \(back.conflicts.joined(separator: ", "))")
        }
    }

    private func seconds(_ milliseconds: Double) -> String {
        String(format: "%.1f", milliseconds / 1000)
    }
}
