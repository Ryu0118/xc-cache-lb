import Foundation

/// One row of an output table in `docs/reference.md`.
package struct FieldDoc: Equatable, Sendable {
    /// The field's JSON path, such as `slots[].holder.pid`.
    package let path: String
    /// `string`, `integer`, `boolean`, `object` or `object[]`.
    package let type: String
    /// Whether the field can be absent.
    package let optional: Bool
    /// What it means.
    package let meaning: String

    package init(_ path: String, _ type: String, _ meaning: String, optional: Bool = false) {
        self.path = path
        self.type = type
        self.optional = optional
        self.meaning = meaning
    }
}

/// The documented shape of what `slots list` and `status` print. The tables in `docs/reference.md` are generated from
/// this, and a test fails when the Codable types and this description disagree, so neither can drift alone.
package enum OutputDocumentation {
    /// The commands whose output tables the reference holds, in order.
    package static let commands = ["slots list", "status"]

    /// The rows documenting `data` of a command.
    package static func fields(for command: String) -> [FieldDoc] {
        switch command {
        case "slots list": repository(prefix: "")
        case "status": status
        default: []
        }
    }

    /// The Markdown table of a command's rows, columns padded to line up.
    package static func table(for command: String) -> String {
        let rows = fields(for: command).map { field in
            ["`\(field.path)`", field.type + (field.optional ? " (optional)" : ""), field.meaning]
        }
        let all = [["Field", "Type", "Meaning"]] + rows
        let widths = (0 ..< 3).map { column in all.map { $0[column].count }.max() ?? 0 }
        func line(_ cells: [String]) -> String {
            "| " + zip(cells, widths).map { $0.padding(toLength: $1, withPad: " ", startingAt: 0) }.joined(separator: " | ") + " |"
        }
        let rule = "| " + widths.map { String(repeating: "-", count: $0) }.joined(separator: " | ") + " |"
        return ([line(all[0]), rule] + rows.map(line)).joined(separator: "\n")
    }

    private static var status: [FieldDoc] {
        [
            FieldDoc("root", "string", "The folder all slots live in"),
            FieldDoc("permits", "object", "The machine-wide cap"),
            FieldDoc("permits.max", "integer", "Heavy commands allowed at once on this Mac"),
            FieldDoc("permits.holders", "object[]", "The commands running now"),
        ] + holder(prefix: "permits.holders[].")
            + [FieldDoc("repositories", "object[]", "Every repository that has slots")]
            + repository(prefix: "repositories[].")
    }

    private static func repository(prefix: String) -> [FieldDoc] {
        [
            FieldDoc("\(prefix)repository", "string", "The repository's main checkout"),
            FieldDoc("\(prefix)directory", "string", "Where its slots live"),
            FieldDoc("\(prefix)slots", "object[]", "One entry per slot that exists"),
        ] + slot(prefix: "\(prefix)slots[].")
    }

    private static func slot(prefix: String) -> [FieldDoc] {
        [
            FieldDoc("\(prefix)n", "integer", "Slot number"),
            FieldDoc("\(prefix)path", "string", "The slot's folder: `src` is the mirrored checkout, `DerivedData` the build data"),
            FieldDoc("\(prefix)busy", "boolean", "Whether a command holds the slot now"),
            FieldDoc("\(prefix)holder", "object", "Who holds it, when busy", optional: true),
        ] + holder(prefix: "\(prefix)holder.") + [
            FieldDoc("\(prefix)warmFor", "string", "The worktree it was last synced from", optional: true),
            FieldDoc("\(prefix)head", "string", "The commit it last built", optional: true),
            FieldDoc("\(prefix)lastUsed", "string", "When it was last used, ISO 8601", optional: true),
            FieldDoc("\(prefix)bytes", "integer", "Size on disk; only with --sizes", optional: true),
        ]
    }

    private static func holder(prefix: String) -> [FieldDoc] {
        [
            FieldDoc("\(prefix)pid", "integer", "Process that holds it"),
            FieldDoc("\(prefix)label", "string", "The command it runs and the worktree it runs for"),
            FieldDoc("\(prefix)seconds", "integer", "How long it has held it"),
        ]
    }
}
