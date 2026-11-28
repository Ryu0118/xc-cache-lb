@testable import XcslotKit
import Synchronization

/// Remembers every progress line.
final class RecordingReporter: ProgressReporting {
    private let recorded = Mutex<[String]>([])

    var lines: [String] {
        recorded.withLock { $0 }
    }

    func note(_ line: String) {
        recorded.withLock { $0.append(line) }
    }
}
