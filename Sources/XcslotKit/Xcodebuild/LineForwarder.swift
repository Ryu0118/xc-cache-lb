import Foundation
import Synchronization

/// Feeds a stream to `sink` line by line, so a path split across two chunks is still rewritten. Only a line that
/// mentions the slot is mapped; everything else passes through byte for byte.
package final class LineForwarder: Sendable {
    private static let newline = UInt8(ascii: "\n")

    private let mapper: PathMapper?
    private let sink: @Sendable (Data) -> Void
    private let tail = Mutex<[UInt8]>([])

    /// Creates a forwarder; without a mapper it still delivers whole lines.
    package init(mapper: PathMapper?, sink: @escaping @Sendable (Data) -> Void) {
        self.mapper = mapper
        self.sink = sink
    }

    /// Accepts the next chunk of the stream.
    package func feed(_ chunk: Data) {
        let ready: [UInt8] = tail.withLock { pending in
            pending += chunk
            guard let last = pending.lastIndex(of: Self.newline) else {
                return []
            }
            let complete = Array(pending[...last])
            pending.removeSubrange(...last)
            return complete
        }
        guard !ready.isEmpty else {
            return
        }
        sink(Data(mapLines(of: ready)))
    }

    /// Delivers the last line when the stream ends without a newline.
    package func finish() {
        let rest = tail.withLock { pending -> [UInt8] in
            defer { pending = [] }
            return pending
        }
        if !rest.isEmpty {
            sink(Data(mapper?.map(rest) ?? rest))
        }
    }

    private func mapLines(of bytes: [UInt8]) -> [UInt8] {
        guard let mapper else {
            return bytes
        }
        var output: [UInt8] = []
        output.reserveCapacity(bytes.count)
        var start = 0
        while start < bytes.count {
            let end = bytes[start...].firstIndex(of: Self.newline) ?? bytes.count - 1
            output += mapper.map(Array(bytes[start ..< end])) + [Self.newline]
            start = end + 1
        }
        return output
    }
}
