import ArgumentParser
import Foundation
import XcslotCLI
import XcslotKit

/// Starts xc-cache-lb: parses the command line, runs the command against a context, and returns the exit status.
package enum CacheLBEntryPoint {
    private static let wrapping: Set = ["xcodebuild", "plan"]

    /// Runs xc-cache-lb from the process's real arguments and exits with its status.
    package static func main() async {
        // A closed pipe (`| head`) must end the output, not the process; xcodebuild still finishes.
        signal(SIGPIPE, SIG_IGN)
        await exit(run(arguments: Array(CommandLine.arguments.dropFirst()), context: .live))
    }

    /// Runs one invocation and returns its exit status. It never calls `exit`, so output always drains and tests can
    /// call it in-process.
    package static func run(arguments: [String], context: CacheLBContext) async -> Int32 {
        // Split first: after the `--` this puts in front of xcodebuild's own arguments, a `--json` is xcodebuild's.
        let (words, jsonRequested) = GlobalFlags.extract(WrappedCommandSplitter.split(arguments, wrapped: wrapping))
        let presenter = OutputPresenter(output: context.output, jsonRequested: jsonRequested, program: "xc-cache-lb")
        let command: any ParsableCommand
        do {
            command = try CacheLBRootCommand.parseAsRoot(words)
        } catch {
            return report(parseError: error, context: context, presenter: presenter)
        }
        guard let runnable = command as? any CacheLBCommand else {
            return showHelp(of: command, context: context, presenter: presenter)
        }
        do {
            return try await runnable.run(context: context, presenter: presenter)
        } catch let error as XcslotError {
            presenter.failure(error)
            return error.code.exitCode
        } catch {
            // Reaching here is a bug, not something the caller did.
            presenter.failure(XcslotError(.internalError, String(describing: error)))
            return ErrorCode.internalError.exitCode
        }
    }

    /// ArgumentParser answers `--help` with a command whose `run` throws the help request; presenting it succeeds.
    private static func showHelp(of command: any ParsableCommand, context: CacheLBContext, presenter: OutputPresenter) -> Int32 {
        do {
            var help = command
            try help.run()
            return 0
        } catch {
            return report(parseError: error, context: context, presenter: presenter)
        }
    }

    /// Help and version go to stdout with status 0; everything else the parser rejects is a usage error.
    private static func report(parseError error: any Error, context: CacheLBContext, presenter: OutputPresenter) -> Int32 {
        let message = CacheLBRootCommand.message(for: error)
        if CacheLBRootCommand.exitCode(for: error) == .success {
            context.output.print(message + "\n")
            return 0
        }
        presenter.failure(XcslotError(.usageError, message, hint: "xc-cache-lb --help lists the commands"))
        return ErrorCode.usageError.exitCode
    }
}
