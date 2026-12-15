import Foundation
import SlotKit

/// One build's whole life in a slot: take it, start it from a candidate, run it, save what it made.
struct BuildExecution {
    let build: PreparedBuild
    let request: SlotRunRequest
    let parts: ExecutionParts

    private var dependencies: SlotDependencies {
        parts.dependencies
    }

    func run() async throws -> Int32 {
        let layout = parts.layout
        let slots = request.slots ?? parts.settings.slots
        try dependencies.fileManager.createDirectory(atPath: parts.settings.root, withIntermediateDirectories: true)
        _ = await CacheSweeper(dependencies: dependencies, settings: parts.settings, cloner: parts.cloner).sweep()
        try dependencies.fileManager.createDirectory(atPath: layout.repository.directory, withIntermediateDirectories: true)
        // Builds of other worktrees may have filled the volume since the last one finished; make room before this one
        // writes its own build data.
        let evictions = parts.pruner.prune()
        if !evictions.isEmpty {
            dependencies.reporter.note("removed \(evictions.count) candidates before the build: \(evictions.map { "\($0.id) (\($0.reason.rawValue))" }.joined(separator: ", "))")
        }
        let label = "\(request.command.prefix(6).joined(separator: " ").prefix(80)) (\(build.repository.worktree))"
        let wait = WaitPolicy(
            milliseconds: Double(waitSeconds) * 1000,
            startedAt: dependencies.clock.now(),
        )
        let knowledge = parts.knowledge.read(at: layout.knowledge)
        let placement = try await parts.chooser.acquire(build, knowledge: knowledge, slots: slots, label: label, wait: wait)
        do {
            let code = try await execute(placement, label: label, wait: wait, slots: slots)
            release(placement)
            parts.store.emptyTrash()
            return code
        } catch {
            release(placement)
            throw error
        }
    }

    private var waitSeconds: Int {
        switch request.wait {
        case .never: 0
        case let .seconds(value): value
        case nil: parts.settings.waitSeconds
        }
    }

    private func release(_ placement: SlotPlacement) {
        placement.lease.map(parts.leases.release)
        dependencies.lock.unlock(placement.slot.lock)
    }

    private func execute(_ placement: SlotPlacement, label: String, wait: WaitPolicy, slots: Int) async throws -> Int32 {
        let startedFrom = try SlotStart(parts: parts, build: build, placement: placement).begin()
        let tee = BuildTee(inner: dependencies.output, worktree: build.repository.worktree)
        let started = dependencies.clock.now()
        let code = try await session(placement, tee: tee, slots: slots)
            .run(head: build.head, label: label, wait: wait, acquirer: acquirer)
        if code == 0, !BuildQuery.asks(request.arguments) {
            SlotFinish(parts: parts, build: build, placement: placement, started: started, startedFrom: startedFrom).complete(digest: tee.digest)
        }
        return code
    }

    private func session(_ placement: SlotPlacement, tee: BuildTee, slots: Int) -> SlotSession {
        let teed = SlotDependencies(
            fileManager: dependencies.fileManager, git: dependencies.git, tools: dependencies.tools, children: dependencies.children,
            processes: dependencies.processes, clock: dependencies.clock, reporter: dependencies.reporter, output: tee,
            environment: dependencies.environment,
        )
        let config = UserConfig(slots: slots, maxConcurrent: slots, waitSeconds: parts.settings.waitSeconds, root: parts.settings.root)
        return SlotSession(
            dependencies: teed, request: request, repository: build.repository, slot: placement.slot, directory: build.directory,
            project: build.project, settings: RunnerSettings(config: config, root: parts.settings.root),
        )
    }

    private var acquirer: SlotAcquirer {
        SlotAcquirer(
            git: dependencies.git, fileManager: dependencies.fileManager, lock: dependencies.lock,
            clock: dependencies.clock, reporter: dependencies.reporter,
        )
    }
}
