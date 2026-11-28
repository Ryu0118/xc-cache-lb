import Foundation
import XcslotKit

/// Writes results and failures as JSON (piped, or with `--json`) or as text for a terminal.
package struct OutputPresenter: Sendable {
    private let output: CLIOutput
    private let json: Bool
    private let program: String

    /// Chooses JSON when `--json` was given or stdout is not a terminal; failures are prefixed with `program`.
    package init(output: CLIOutput, jsonRequested: Bool, program: String = "xcslot") {
        self.output = output
        self.program = program
        json = jsonRequested || !output.standardOutputIsTerminal
    }

    /// Prints a successful result to stdout.
    package func success<Payload: Encodable & Sendable>(
        _ result: CommandOutput<Payload>,
        render: (@Sendable (CommandOutput<Payload>) -> String)? = nil,
    ) throws {
        if json {
            try output.print(Self.encode(SuccessEnvelope(data: result.data, summary: result.summary, next: result.next)) + "\n")
            return
        }
        let text = try render?(result) ?? result.summary ?? Self.encode(result.data)
        output.print(TerminalText.safe(text) + "\n")
        for hint in result.next {
            output.print("  next: \(TerminalText.safe(hint.command))  (\(TerminalText.safe(hint.why)))\n")
        }
    }

    /// Prints a failure to stderr, always, so a wrapped command's stdout stays its own.
    package func failure(_ error: XcslotError) {
        if json, let text = try? Self.encode(FailureEnvelope(error: error)) {
            output.printError(text + "\n")
            return
        }
        output.printError("\(program): \(TerminalText.safe(error.message)) [\(error.code.rawValue)]\n")
        if let hint = error.hint {
            output.printError("  \(TerminalText.safe(hint))\n")
        }
        for hint in error.next {
            output.printError("  next: \(TerminalText.safe(hint.command))  (\(TerminalText.safe(hint.why)))\n")
        }
    }

    /// The compact JSON of `value` with every string made safe to show.
    static func encode(_ value: some Encodable) throws -> String {
        let plain = JSONEncoder()
        let tree = try JSONDecoder().decode(JSONValue.self, from: plain.encode(value))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try String(decoding: encoder.encode(tree.sanitized()), as: UTF8.self)
    }
}

private struct SuccessEnvelope<Payload: Encodable>: Encodable {
    let ok = true
    let data: Payload
    let summary: String?
    let next: [NextCommand]

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ok, forKey: .ok)
        try container.encode(data, forKey: .data)
        try container.encodeIfPresent(summary, forKey: .summary)
        if !next.isEmpty {
            try container.encode(next, forKey: .next)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case ok, data, summary, next
    }
}

private struct FailureEnvelope: Encodable {
    let ok = false
    let error: XcslotError
}

private extension JSONValue {
    func sanitized() -> JSONValue {
        switch self {
        case let .string(text): .string(TerminalText.safe(text))
        case let .array(items): .array(items.map { $0.sanitized() })
        case let .object(fields): .object(fields.mapValues { $0.sanitized() })
        case .null, .bool, .int, .double: self
        }
    }
}
