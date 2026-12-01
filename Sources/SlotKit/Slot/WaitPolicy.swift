/// How long a command may wait for a slot or a permit, counted from when it started.
package struct WaitPolicy: Equatable, Sendable {
    /// The longest wait in milliseconds; 0 fails at once.
    package let milliseconds: Double
    /// When the command started, in milliseconds since the epoch.
    package let startedAt: Double

    package init(milliseconds: Double, startedAt: Double) {
        self.milliseconds = milliseconds
        self.startedAt = startedAt
    }
}
