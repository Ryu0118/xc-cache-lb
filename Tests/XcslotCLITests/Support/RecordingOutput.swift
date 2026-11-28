import Foundation
import Synchronization
@testable import XcslotCLI

/// Captures everything a command writes.
final class RecordingOutput: Sendable {
    private let streams = Mutex<(stdout: Data, stderr: Data)>((Data(), Data()))

    var stdout: String {
        String(decoding: streams.withLock { $0.stdout }, as: UTF8.self)
    }

    var stderr: String {
        String(decoding: streams.withLock { $0.stderr }, as: UTF8.self)
    }

    func output(isTerminal: Bool = false) -> CLIOutput {
        CLIOutput(
            standardOutput: { chunk in self.streams.withLock { $0.stdout.append(chunk) } },
            standardError: { chunk in self.streams.withLock { $0.stderr.append(chunk) } },
            standardOutputIsTerminal: isTerminal,
        )
    }
}
