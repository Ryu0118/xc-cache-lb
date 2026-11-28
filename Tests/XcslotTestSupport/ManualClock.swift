import XcslotKit
import Synchronization

/// A clock the test moves by hand; sleeping advances it instead of waiting.
package final class ManualClock: Clocking {
    private let milliseconds: Mutex<Double>

    package init(now: Double) {
        milliseconds = Mutex(now)
    }

    package func now() -> Double {
        milliseconds.withLock { $0 }
    }

    package func sleep(milliseconds duration: Int) async {
        advance(Double(duration))
    }

    package func advance(_ duration: Double) {
        milliseconds.withLock { $0 += duration }
    }
}
