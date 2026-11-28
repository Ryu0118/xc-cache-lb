@testable import XcslotKit
import Synchronization

/// A clock the test moves by hand; sleeping advances it instead of waiting.
final class FakeClock: Clocking {
    private let milliseconds: Mutex<Double>
    private let onSleep: @Sendable () -> Void

    init(now: Double = 1_000_000, onSleep: @escaping @Sendable () -> Void = {}) {
        milliseconds = Mutex(now)
        self.onSleep = onSleep
    }

    func now() -> Double {
        milliseconds.withLock { $0 }
    }

    func sleep(milliseconds duration: Int) async {
        advance(Double(duration))
        onSleep()
    }

    func advance(_ duration: Double) {
        milliseconds.withLock { $0 += duration }
    }
}
