import Foundation

/// Where the wrapped command's own output goes. stdout belongs to the wrapped command; xcslot's lines use
/// `ProgressReporting`.
package protocol OutputWriting: Sendable {
    /// Writes bytes to stdout.
    func writeStandardOutput(_ data: Data)
    /// Writes bytes to stderr.
    func writeStandardError(_ data: Data)
}
