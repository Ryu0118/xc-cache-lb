import ArgumentParser
import XcslotKit

/// Deletes slots and their build data.
struct SlotsRemoveCommand: ContextualCommand {
    static let meta = CommandMeta(
        examples: ["xcslot slots remove 2 --yes", "xcslot slots remove --all --yes"],
        errors: [.notARepository, .slotNotFound, .confirmationRequired, .stateInvalid],
        destructive: true,
    )

    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Delete slots and their build data; the next build in a removed slot is a cold one",
        discussion: meta.helpText,
    )

    @Argument(help: "The slot to remove.")
    var number: Int?

    @Flag(name: .customLong("all"), help: "Remove every slot of this repository.")
    var all = false

    @Flag(name: .customLong("yes"), help: "Confirm the deletion.")
    var yes = false

    @Option(name: .customLong("from"), help: ArgumentHelp("The repository to act on, instead of the current directory.", valueName: "dir"))
    var from: String?

    /// Removes the named slots when `--yes` was given.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let result = try await SlotsRemoveRunner(dependencies: context.dependencies)
            .run(number: number, all: all, confirmed: yes, from: from)
        let busy = result.busy.isEmpty ? "" : "; \(result.busy.map(String.init).joined(separator: ", ")) busy, left alone"
        try presenter.success(CommandOutput(data: result, summary: "Removed \(result.removed.count) slot(s)\(busy)"))
        return 0
    }
}
