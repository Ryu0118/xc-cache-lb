import ArgumentParser
import CacheLBKit
import XcslotCLI

/// Applies the storage policy now.
struct PruneCommand: CacheLBCommand {
    static let configuration = CommandConfiguration(
        commandName: "prune",
        abstract: "Remove saved caches the storage policy says to; one a running build uses is never removed",
    )

    @Flag(name: .customLong("dry-run"), help: "Only show what would be removed.")
    var dryRun = false

    @Option(name: .customLong("from"), help: ArgumentHelp("A directory of the repository, instead of the current one.", valueName: "dir"))
    var from: String?

    /// Prunes and prints what was removed.
    func run(context: CacheLBContext, presenter: OutputPresenter) async throws -> Int32 {
        let report = try await CachePruneRunner(
            dependencies: context.dependencies, settings: context.settings(), space: context.space, cloner: context.cloner,
        ).run(from: from, dryRun: dryRun)
        try presenter.success(CommandOutput(data: report)) { output in
            let verb = output.data.dryRun ? "would remove" : "removed"
            return output.data.removed.isEmpty ? "nothing to remove" : "\(verb) \(output.data.removed.count): " + output.data.removed.joined(separator: ", ")
        }
        return 0
    }
}
