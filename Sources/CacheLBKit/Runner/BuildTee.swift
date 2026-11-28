import Foundation
import Synchronization
import XcslotKit

/// Passes the wrapped command's output through unchanged and reads it for what the build teaches about the project.
package final class BuildTee: OutputWriting {
    private let inner: any OutputWriting
    private let state: Mutex<BuildLogDigest>

    package init(inner: some OutputWriting, worktree: String) {
        self.inner = inner
        state = Mutex(BuildLogDigest(worktree: worktree))
    }

    /// What the output so far showed.
    package var digest: BuildLogDigest {
        state.withLock { $0 }
    }

    /// Writes bytes to stdout and reads them.
    package func writeStandardOutput(_ data: Data) {
        inner.writeStandardOutput(data)
        read(data)
    }

    /// Writes bytes to stderr and reads them.
    package func writeStandardError(_ data: Data) {
        inner.writeStandardError(data)
        read(data)
    }

    private func read(_ data: Data) {
        let text = String(decoding: data, as: UTF8.self)
        state.withLock { digest in
            for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
                digest.feed(String(line))
            }
        }
    }
}
