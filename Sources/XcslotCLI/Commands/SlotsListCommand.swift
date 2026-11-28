import ArgumentParser
import XcslotKit

/// Shows each slot of the repository.
struct SlotsListCommand: ContextualCommand {
    static let meta = CommandMeta(
        examples: ["xcslot slots list", "xcslot slots list --sizes --json"],
        errors: [.notARepository, .stateInvalid],
    )

    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "Show each slot: who holds it, which worktree it is warm for, how big it is",
        discussion: meta.helpText,
    )

    @Option(name: .customLong("from"), help: ArgumentHelp("The repository to look at, instead of the current directory.", valueName: "dir"))
    var from: String?

    @Flag(name: .customLong("sizes"), help: "Measure each slot on disk (takes a few seconds for large slots).")
    var sizes = false

    /// Prints the slots of the repository.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let slots = try await SlotsListRunner(dependencies: context.dependencies).run(from: from, sizes: sizes)
        let next = [NextCommand.read(.status, why: "it also shows the machine-wide cap and other repositories")]
        try presenter.success(CommandOutput(data: slots, next: next)) { SlotRendering.render($0.data) }
        return 0
    }
}
