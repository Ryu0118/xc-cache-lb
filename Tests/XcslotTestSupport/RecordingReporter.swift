import XcslotKit
import Synchronization

/// Remembers every progress line.
package final class RecordingReporter: StatusReporting {
    private let recorded = Mutex<[String]>([])

    package init() {}

    package var lines: [String] {
        recorded.withLock { $0 }
    }

    package func note(_ line: String) {
        recorded.withLock { $0.append(line) }
    }
}
