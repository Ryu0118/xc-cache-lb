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

    @Flag(name: .customLong("sweep"), help: "Also remove the build data of repositories that are gone or idle, and of idle slots, now.")
    var sweep = false

    @Option(name: .customLong("from"), help: ArgumentHelp("A directory of the repository, instead of the current one.", valueName: "dir"))
    var from: String?

    /// Prunes and prints what was removed.
    func run(context: CacheLBContext, presenter: OutputPresenter) async throws -> Int32 {
        let report = try await CachePruneRunner(
            dependencies: context.dependencies, settings: context.settings(), space: context.space, cloner: context.cloner,
        ).run(from: from, dryRun: dryRun, sweep: sweep)
        try presenter.success(CommandOutput(data: report)) { output in
            let verb = output.data.dryRun ? "would remove" : "removed"
            let swept = output.data.sweptRepositories + output.data.sweptSlots
            let candidates = output.data.removed.isEmpty ? "no candidates to remove" : "\(verb) \(output.data.removed.count): " + output.data.removed.joined(separator: ", ")
            return swept.isEmpty ? candidates : candidates + "\nswept: " + swept.joined(separator: ", ")
        }
        return 0
    }
}
