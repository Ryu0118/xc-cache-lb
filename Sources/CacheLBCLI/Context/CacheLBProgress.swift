import XcslotCLI
import XcslotKit

/// xc-cache-lb's own lines: prefixed with `xc-cache-lb:` on stderr, so the build's stdout stays the build's.
package struct CacheLBProgress: StatusReporting {
    private let output: CLIOutput

    package init(output: CLIOutput) {
        self.output = output
    }

    /// Writes one line to stderr.
    package func note(_ line: String) {
        output.printError("xc-cache-lb: \(line)\n")
    }
}
