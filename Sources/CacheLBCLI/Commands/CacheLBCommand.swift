import ArgumentParser
import XcslotCLI

/// A command that runs against an injected context and returns the exit status it ends with.
protocol CacheLBCommand: AsyncParsableCommand {
    /// Runs the command. An `XcslotError` thrown here is presented as the failure and mapped to its exit status.
    func run(context: CacheLBContext, presenter: OutputPresenter) async throws -> Int32
}
