import ArgumentParser
import XcslotKit

/// The root of the command tree. Run without a subcommand it prints the help and reports a usage error.
struct XcslotRootCommand: ContextualCommand {
    static let meta = CommandMeta(examples: [], errors: [])

    static let configuration = CommandConfiguration(
        commandName: "xcslot",
        abstract: "Warm Xcode build slots for parallel coding agents",
        version: XcslotVersion.current,
        subcommands: [
            XcodebuildCommand.self, RunCommand.self, SlotsCommand.self, StatusCommand.self,
            DoctorCommand.self, CommandsCommand.self, SkillCommand.self,
        ],
    )

    @Flag(name: .customLong("json"), help: "Print JSON even in a terminal (always on when output is piped).")
    var json = false

    /// Prints the help; naming no command is a usage error.
    func run(context: CLIContext, presenter _: OutputPresenter) async throws -> Int32 {
        context.output.print(Self.helpMessage() + "\n")
        return ErrorCode.usageError.exitCode
    }
}
