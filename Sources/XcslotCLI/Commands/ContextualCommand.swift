import ArgumentParser
import XcslotKit

/// A command that runs against an injected context and returns the exit status it ends with.
package protocol ContextualCommand: AsyncParsableCommand {
    /// What the command's help and the catalog say about it.
    static var meta: CommandMeta { get }

    /// Runs the command. An `XcslotError` thrown here is presented as the failure and mapped to its exit status.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32
}
