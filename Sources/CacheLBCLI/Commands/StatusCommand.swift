import ArgumentParser
import CacheLBKit
import XcslotCLI

/// Shows the repository's slots and saved candidates.
struct StatusCommand: CacheLBCommand {
    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "The repository's slots, its saved caches, and what pruning would remove",
    )

    @Option(name: .customLong("from"), help: ArgumentHelp("A directory of the repository, instead of the current one.", valueName: "dir"))
    var from: String?

    /// Prints the slots and candidates.
    func run(context: CacheLBContext, presenter: OutputPresenter) async throws -> Int32 {
        let report = try await CacheStatusRunner(
            dependencies: context.dependencies, settings: context.settings(), space: context.space, cloner: context.cloner,
        ).run(from: from)
        try presenter.success(CommandOutput(data: report)) { StatusRendering.render($0.data) }
        return 0
    }
}
