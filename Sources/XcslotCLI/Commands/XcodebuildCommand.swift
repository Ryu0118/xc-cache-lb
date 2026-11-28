import ArgumentParser
import XcslotKit

/// Runs xcodebuild in a warm slot.
struct XcodebuildCommand: ContextualCommand {
    static let meta = CommandMeta(
        examples: [
            "xcslot xcodebuild -scheme App -destination 'generic/platform=iOS Simulator' build",
            "xcslot xcodebuild --products-to build/Products -scheme App -destination 'generic/platform=iOS Simulator' build",
            "xcslot xcodebuild --no-wait -scheme App test",
        ],
        errors: [.notARepository, .toolMissing, .slotsBusy, .prepareFailed, .syncFailed, .stateInvalid],
        passthrough: true,
    )

    static let configuration = CommandConfiguration(
        commandName: "xcodebuild",
        abstract: "Run xcodebuild in a warm slot: put `xcslot` in front of the command you already have",
        discussion: meta.helpText,
    )

    @OptionGroup var options: SlotRunOptions

    @Argument(help: "xcodebuild's arguments, unchanged")
    var arguments: [String] = []

    /// Runs xcodebuild in a slot and returns its exit status.
    func run(context: CLIContext, presenter _: OutputPresenter) async throws -> Int32 {
        try await SlotRunner(dependencies: context.dependencies).run(options.request(wrapped: .xcodebuild, arguments: arguments))
    }
}
