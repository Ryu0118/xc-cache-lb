/// An expected failure: what went wrong, how to fix it, and what to run next. Anything else thrown is a bug.
package struct XcslotError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The closed failure class; it decides the exit status.
    package let code: ErrorCode
    /// What went wrong.
    package let message: String
    /// How to fix it, when there is something to say.
    package let hint: String?
    /// Machine-readable facts about the failure.
    package let details: [String: JSONValue]?
    /// Read-only commands that help.
    package let next: [NextCommand]

    /// The message, so the error prints readably.
    package var description: String {
        message
    }

    /// Whether the same command may succeed later.
    package var retryable: Bool {
        code.isRetryable
    }

    package init(
        _ code: ErrorCode,
        _ message: String,
        hint: String? = nil,
        details: [String: JSONValue]? = nil,
        next: [NextCommand] = [],
    ) {
        self.code = code
        self.message = message
        self.hint = hint
        self.details = details
        self.next = next
    }
}

extension XcslotError: Encodable {
    private enum CodingKeys: String, CodingKey {
        case code, message, hint, retryable, details, next
    }

    /// Encodes the JSON error object agents read on stderr.
    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(code, forKey: .code)
        try container.encode(message, forKey: .message)
        try container.encodeIfPresent(hint, forKey: .hint)
        try container.encode(retryable, forKey: .retryable)
        try container.encodeIfPresent(details, forKey: .details)
        if !next.isEmpty {
            try container.encode(next, forKey: .next)
        }
    }
}
