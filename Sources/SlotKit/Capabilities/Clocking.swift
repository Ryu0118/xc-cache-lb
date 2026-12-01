import Foundation

/// Wall-clock time and waiting, so a test never sleeps for real.
package protocol Clocking: Sendable {
    /// Milliseconds since the Unix epoch.
    func now() -> Double
    /// Suspends the caller for about this long.
    func sleep(milliseconds: Int) async
}

/// The system clock.
package struct SystemClock: Clocking {
    package init() {}

    /// Milliseconds since the Unix epoch.
    package func now() -> Double {
        (Date().timeIntervalSince1970 * 1000).rounded()
    }

    /// Suspends the current task; cancellation ends the wait early.
    package func sleep(milliseconds: Int) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }
}
