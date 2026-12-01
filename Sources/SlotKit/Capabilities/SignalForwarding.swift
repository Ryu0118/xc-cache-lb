import Foundation

/// Passes Ctrl-C and its siblings on to the wrapped command while xcslot waits for it, so xcodebuild stops when the
/// agent interrupts xcslot. The parent ignores the signals meanwhile; the child gets default dispositions from
/// swift-subprocess, so it still dies from them.
final class SignalForwarding: Sendable {
    private static let signals = [SIGINT, SIGTERM, SIGHUP]

    private let sources: [any DispatchSourceSignal]

    init(forward: @escaping @Sendable (Int32) -> Void) {
        sources = Self.signals.map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { forward(number) }
            source.resume()
            return source
        }
    }

    /// Stops forwarding and restores the default handling.
    func stop() {
        for source in sources {
            source.cancel()
        }
        for number in Self.signals {
            signal(number, SIG_DFL)
        }
    }
}
