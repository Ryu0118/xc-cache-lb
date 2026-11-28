import Foundation
import XcslotKit

/// xcslot's own lines: prefixed with `xcslot:` and written to stderr, so the wrapped command's stdout stays its own.
package struct CLIProgress: StatusReporting {
    private let output: CLIOutput

    /// Creates a reporter that writes through `output`.
    package init(output: CLIOutput) {
        self.output = output
    }

    /// Writes one `xcslot:` line to stderr.
    package func note(_ line: String) {
        output.printError("xcslot: \(line)\n")
    }
}
