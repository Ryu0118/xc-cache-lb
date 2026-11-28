@testable import XcslotKit
import Synchronization

/// A clock the test moves by hand; sleeping advances it instead of waiting.
final class ManualClock: Clocking {
    private let milliseconds: Mutex<Double>

    init(now: Double) {
        milliseconds = Mutex(now)
    }

    func now() -> Double {
        milliseconds.withLock { $0 }
    }

    func sleep(milliseconds duration: Int) async {
        advance(Double(duration))
    }

    func advance(_ duration: Double) {
        milliseconds.withLock { $0 += duration }
    }
}
