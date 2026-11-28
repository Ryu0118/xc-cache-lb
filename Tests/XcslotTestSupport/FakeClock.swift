import Synchronization
import XcslotKit

/// A clock the test moves by hand; sleeping advances it instead of waiting.
package final class FakeClock: Clocking {
    private let milliseconds: Mutex<Double>
    private let onSleep: @Sendable () -> Void

    package init(now: Double = 1_000_000, onSleep: @escaping @Sendable () -> Void = {}) {
        milliseconds = Mutex(now)
        self.onSleep = onSleep
    }

    package func now() -> Double {
        milliseconds.withLock { $0 }
    }

    package func sleep(milliseconds duration: Int) async {
        advance(Double(duration))
        onSleep()
    }

    package func advance(_ duration: Double) {
        milliseconds.withLock { $0 += duration }
    }
}
