import ArgumentParser
import XcslotKit

/// Lists every command for agents.
struct CommandsCommand: ContextualCommand {
    static let meta = CommandMeta(examples: ["xcslot commands --json"], errors: [])

    static let configuration = CommandConfiguration(
        commandName: "commands",
        abstract: "List every command with its options, examples and errors, for agents",
        discussion: meta.helpText,
    )

    /// Prints the catalog.
    func run(context _: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let catalog = try CatalogData(version: XcslotVersion.current, commands: CommandCatalog().entries())
        try presenter.success(CommandOutput(data: catalog))
        return 0
    }
}

/// The data `xcslot commands` prints.
struct CatalogData: Encodable, Sendable {
    let version: String
    let commands: [CommandCatalog.Entry]
}
