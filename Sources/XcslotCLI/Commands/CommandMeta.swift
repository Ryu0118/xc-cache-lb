import XcslotKit

/// Facts about a command that its help text and `xcslot commands` are both built from.
package struct CommandMeta: Sendable {
    /// Commands to try.
    package let examples: [String]
    /// Expected failures. Parse failures and bugs are added for every command.
    package let errors: [ErrorCode]
    /// Deletes something; needs `--yes`.
    package let destructive: Bool
    /// Passes its arguments to another program, whose output and exit code it hands through.
    package let passthrough: Bool

    package init(examples: [String], errors: [ErrorCode], destructive: Bool = false, passthrough: Bool = false) {
        self.examples = examples
        self.errors = errors
        self.destructive = destructive
        self.passthrough = passthrough
    }

    /// Every error the command can report, including the two that every command can.
    package var allErrors: [ErrorCode] {
        var seen = Set<ErrorCode>()
        return ([.usageError, .internalError] + errors).filter { seen.insert($0).inserted }
    }

    /// The footer of the command's `--help`.
    package var helpText: String {
        let output = passthrough
            ? "Output: the wrapped command's own stdout, stderr and exit code; xcslot's lines go to stderr with an `xcslot:` prefix"
            : "Output: JSON when piped or with --json: { ok, data, summary?, next? } on stdout; failures as { ok: false, error } on stderr"
        return (["Examples:"] + examples.map { "  $ \($0)" } + ["", "Errors: \(allErrors.map(\.rawValue).joined(separator: ", "))", output])
            .joined(separator: "\n")
    }
}
