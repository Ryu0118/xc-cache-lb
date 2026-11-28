import XcslotKit

/// What a command prints on success: the data, an optional one-line summary and hints for what to run next.
package struct CommandOutput<Payload: Encodable & Sendable>: Sendable {
    /// The command's result.
    package let data: Payload
    /// A one-line summary for people.
    package let summary: String?
    /// Read-only commands that help next.
    package let next: [NextCommand]

    package init(data: Payload, summary: String? = nil, next: [NextCommand] = []) {
        self.data = data
        self.summary = summary
        self.next = next
    }
}
