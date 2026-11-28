import Foundation
import Synchronization
import XcslotKit

/// Where xcslot writes. Injected so tests can record what a command prints; stdout belongs to the wrapped command or
/// to the command's data, and xcslot's own lines go to stderr.
package struct CLIOutput: Sendable, OutputWriting {
    /// Writes bytes to stdout.
    package let standardOutput: @Sendable (Data) -> Void
    /// Writes bytes to stderr.
    package let standardError: @Sendable (Data) -> Void
    /// Whether stdout is a terminal, which chooses human output over JSON.
    package let standardOutputIsTerminal: Bool

    package init(
        standardOutput: @escaping @Sendable (Data) -> Void,
        standardError: @escaping @Sendable (Data) -> Void,
        standardOutputIsTerminal: Bool,
    ) {
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.standardOutputIsTerminal = standardOutputIsTerminal
    }

    /// The process's real stdout and stderr. Once a reader is gone (`| head`), later output is dropped instead of
    /// failing, so the wrapped command still finishes and its exit code comes back.
    package static var live: CLIOutput {
        CLIOutput(
            standardOutput: StreamWriter(handle: .standardOutput).write,
            standardError: StreamWriter(handle: .standardError).write,
            standardOutputIsTerminal: isatty(STDOUT_FILENO) == 1,
        )
    }

    /// Writes bytes to stdout.
    package func writeStandardOutput(_ data: Data) {
        standardOutput(data)
    }

    /// Writes bytes to stderr.
    package func writeStandardError(_ data: Data) {
        standardError(data)
    }

    /// Writes text to stdout.
    package func print(_ text: String) {
        standardOutput(Data(text.utf8))
    }

    /// Writes text to stderr.
    package func printError(_ text: String) {
        standardError(Data(text.utf8))
    }
}

private final class StreamWriter: Sendable {
    private let handle: FileHandle
    private let closed = Mutex(false)

    init(handle: FileHandle) {
        self.handle = handle
    }

    @Sendable
    func write(_ data: Data) {
        if closed.withLock({ $0 }) {
            return
        }
        do {
            try handle.write(contentsOf: data)
        } catch {
            closed.withLock { $0 = true }
        }
    }
}
