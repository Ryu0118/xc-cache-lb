import ArgumentParser
import Foundation
import XcslotKit

/// Starts xcslot: parses the command line, runs the command against a context, and returns the exit status.
package enum XcslotEntryPoint {
    /// Runs xcslot from the process's real arguments and exits with its status.
    package static func main() async {
        // A closed pipe (`| head`) must end the output, not the process; the wrapped command still finishes.
        signal(SIGPIPE, SIG_IGN)
        let status = await run(arguments: Array(CommandLine.arguments.dropFirst()), context: .live)
        exit(status)
    }

    /// Runs one invocation and returns its exit status. It never calls `exit`, so output always drains and tests can
    /// call it in-process.
    package static func run(arguments: [String], context: CLIContext) async -> Int32 {
        // Split first: after the `--` this puts in front of the wrapped command's own arguments, a `--json` is the wrapped
        // command's, and only the words before it are xcslot's.
        let (words, jsonRequested) = GlobalFlags.extract(WrappedCommandSplitter.split(arguments))
        let presenter = OutputPresenter(output: context.output, jsonRequested: jsonRequested)
        let command: any ParsableCommand
        do {
            command = try XcslotRootCommand.parseAsRoot(words)
        } catch {
            return report(parseError: error, context: context, presenter: presenter)
        }
        guard let contextual = command as? any ContextualCommand else {
            return showHelp(of: command, context: context, presenter: presenter)
        }
        do {
            return try await contextual.run(context: context, presenter: presenter)
        } catch let error as XcslotError {
            presenter.failure(error)
            return error.code.exitCode
        } catch {
            // Reaching here is a bug in xcslot, not something the caller did.
            presenter.failure(XcslotError(.internalError, String(describing: error)))
            return ErrorCode.internalError.exitCode
        }
    }

    /// ArgumentParser answers `--help` and `help <command>` with a command of its own whose `run` throws the help
    /// request; presenting that request prints the right help and succeeds.
    private static func showHelp(of command: any ParsableCommand, context: CLIContext, presenter: OutputPresenter) -> Int32 {
        do {
            var help = command
            try help.run()
            return 0
        } catch {
            return report(parseError: error, context: context, presenter: presenter)
        }
    }

    /// Help and version go to stdout with status 0; everything else the parser rejects is a usage error.
    private static func report(parseError error: any Error, context: CLIContext, presenter: OutputPresenter) -> Int32 {
        let message = XcslotRootCommand.message(for: error)
        if XcslotRootCommand.exitCode(for: error) == .success {
            context.output.print(message + "\n")
            return 0
        }
        presenter.failure(XcslotError(
            .usageError,
            message,
            hint: "Every command, its options and examples are in the catalog",
            next: [NextCommand.read(.commands, why: "it lists every command with its options and examples", flags: [.on("json")])],
        ))
        return ErrorCode.usageError.exitCode
    }
}
