import Foundation
import SlotKit
import Synchronization

/// Passes the wrapped command's output through unchanged and reads it for what the build teaches about the project.
package final class BuildTee: OutputWriting {
    private struct Reading {
        var digest: BuildLogDigest
        /// The end of the last chunk after its last newline: a line the next chunk finishes.
        var partial = ""
    }

    private let inner: any OutputWriting
    private let state: Mutex<Reading>

    package init(inner: some OutputWriting, worktree: String) {
        self.inner = inner
        state = Mutex(Reading(digest: BuildLogDigest(worktree: worktree)))
    }

    /// What the output so far showed, its unfinished last line included.
    package var digest: BuildLogDigest {
        state.withLock { reading in
            var digest = reading.digest
            if !reading.partial.isEmpty {
                digest.feed(reading.partial)
            }
            return digest
        }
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

    /// Feeds whole lines only: a pipe cuts output wherever its buffer ends, and half a line read as a line is misread.
    private func read(_ data: Data) {
        let text = String(decoding: data, as: UTF8.self)
        state.withLock { reading in
            var lines = (reading.partial + text).split(separator: "\n", omittingEmptySubsequences: false)
            reading.partial = String(lines.removeLast())
            for line in lines where !line.isEmpty {
                reading.digest.feed(String(line))
            }
        }
    }
}
