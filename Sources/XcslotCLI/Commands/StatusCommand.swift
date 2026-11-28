import ArgumentParser
import XcslotKit

/// Shows who holds what right now.
struct StatusCommand: ContextualCommand {
    static let meta = CommandMeta(examples: ["xcslot status", "xcslot status --json"], errors: [.stateInvalid])

    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Who holds what right now: every repository's slots and the machine-wide cap",
        discussion: meta.helpText,
    )

    /// Prints every repository's slots and the permit cap.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let report = try await StatusRunner(dependencies: context.dependencies).run()
        try presenter.success(CommandOutput(data: report)) { output in
            let permits = output.data.permits
            let lines = ["permits: \(permits.holders.count) of \(permits.max) in use"]
                + permits.holders.map { "  \($0.label), \($0.seconds)s, pid \($0.pid)" }
                + output.data.repositories.map(SlotRendering.render)
            return lines.joined(separator: "\n")
        }
        return 0
    }
}
