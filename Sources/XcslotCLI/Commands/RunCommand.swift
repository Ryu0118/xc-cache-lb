import ArgumentParser
import XcslotKit

/// Runs any build command in a warm slot.
struct RunCommand: ContextualCommand {
    static let meta = CommandMeta(
        examples: ["xcslot run -- swift build", "xcslot run -- swift test --filter ParserTests"],
        errors: [.notARepository, .toolMissing, .slotsBusy, .prepareFailed, .syncFailed, .stateInvalid],
        passthrough: true,
    )

    static let configuration = CommandConfiguration(
        commandName: "run",
        abstract: "Run any build command in a warm slot, in the slot's copy of the current directory",
        discussion: meta.helpText,
    )

    @OptionGroup var options: SlotRunOptions

    @Argument(help: "the command and its arguments, after --")
    var arguments: [String] = []

    /// Runs the command in a slot and returns its exit status.
    func run(context: CLIContext, presenter _: OutputPresenter) async throws -> Int32 {
        try await SlotRunner(dependencies: context.dependencies).run(options.request(wrapped: .run, arguments: arguments))
    }
}
