import ArgumentParser
import XcslotKit

/// Runs the daily housekeeping now.
struct SlotsPruneCommand: ContextualCommand {
    static let meta = CommandMeta(examples: ["xcslot slots prune"], errors: [.stateInvalid], destructive: true)

    static let configuration = CommandConfiguration(
        commandName: "prune",
        abstract: "Run the daily housekeeping now: slots of deleted repositories, and extra slots idle for a day",
        discussion: meta.helpText,
    )

    /// Removes orphaned and expired slots.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let swept = try await SlotsPruneRunner(dependencies: context.dependencies).run()
        try presenter.success(CommandOutput(
            data: swept,
            summary: "Removed \(swept.orphanedRepos.count) orphaned repositories and \(swept.expiredSlots.count) expired slots",
        ))
        return 0
    }
}
