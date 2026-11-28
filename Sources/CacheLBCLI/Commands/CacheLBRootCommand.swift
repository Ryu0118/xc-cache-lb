import ArgumentParser
import CacheLBKit
import XcslotCLI
import XcslotKit

/// The root of the command tree. Run without a subcommand it prints the help and reports a usage error.
struct CacheLBRootCommand: CacheLBCommand {
    static let configuration = CommandConfiguration(
        commandName: "xc-cache-lb",
        abstract: "Cache-aware Xcode builds: each build starts from the saved cache that suits it best",
        version: XcslotVersion.current,
        subcommands: [BuildCommand.self, PlanCommand.self, StatusCommand.self, PruneCommand.self],
    )

    @Flag(name: .customLong("json"), help: "Print JSON even in a terminal (always on when output is piped).")
    var json = false

    /// Prints the help; naming no command is a usage error.
    func run(context: CacheLBContext, presenter _: OutputPresenter) async throws -> Int32 {
        context.output.print(Self.helpMessage() + "\n")
        return ErrorCode.usageError.exitCode
    }
}
