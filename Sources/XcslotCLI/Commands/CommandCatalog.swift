import ArgumentParser
import Foundation
import XcslotKit

/// Every command with its options, examples and errors, for agents. Options and arguments are read from
/// ArgumentParser's own description of the command tree, so they cannot drift from what the parser accepts.
package struct CommandCatalog: Sendable {
    /// One command in the catalog.
    package struct Entry: Encodable, Sendable, Equatable {
        /// A positional argument.
        package struct Argument: Encodable, Sendable, Equatable {
            /// The argument's name.
            package let name: String
            /// Whether it must be given.
            package let required: Bool
            /// What it is.
            package let description: String
        }

        /// An option or flag.
        package struct Option: Encodable, Sendable, Equatable {
            /// The flag spelling, such as `--wait <seconds>`.
            package let flags: String
            /// What it does.
            package let description: String
            /// Its default, when it has one.
            package let `default`: String?
        }

        /// The command path, such as `slots list`.
        package let command: String
        /// What it does.
        package let description: String
        /// Its positional arguments.
        package let arguments: [Argument]
        /// Its options.
        package let options: [Option]
        /// Commands to try.
        package let examples: [String]
        /// Expected failures.
        package let errors: [String]
        /// Whether it deletes something.
        package let destructive: Bool
        /// Whether it hands another program's output through.
        package let passthrough: Bool
    }

    /// The meta of every described command, by path, in the order the catalog lists them.
    static let described: [(path: String, meta: CommandMeta)] = [
        ("xcodebuild", XcodebuildCommand.meta),
        ("run", RunCommand.meta),
        ("slots list", SlotsListCommand.meta),
        ("slots remove", SlotsRemoveCommand.meta),
        ("slots prune", SlotsPruneCommand.meta),
        ("status", StatusCommand.meta),
        ("doctor", DoctorCommand.meta),
        ("commands", CommandsCommand.meta),
        ("skill print", SkillPrintCommand.meta),
        ("skill install", SkillInstallCommand.meta),
    ]

    package init() {}

    /// The catalog of the whole command tree.
    package func entries() throws -> [Entry] {
        let tree = try Self.dumpedTree()
        var entries: [Entry] = []
        Self.visit(tree, parents: [], isRoot: true, into: &entries)
        return entries
    }

    private static func dumpedTree() throws -> JSONValue {
        let text: String
        do {
            _ = try XcslotRootCommand.parseAsRoot(["--experimental-dump-help"])
            throw XcslotError(.internalError, "ArgumentParser did not describe the command tree")
        } catch let error as XcslotError {
            throw error
        } catch {
            text = XcslotRootCommand.message(for: error)
        }
        guard case let .object(top) = try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)), let command = top["command"] else {
            throw XcslotError(.internalError, "ArgumentParser's command description has an unexpected shape")
        }
        return command
    }

    private static func visit(_ node: JSONValue, parents: [String], isRoot: Bool, into entries: inout [Entry]) {
        guard case let .object(fields) = node else {
            return
        }
        let here = isRoot ? [] : parents + [fields["commandName"]?.text ?? ""]
        for child in fields["subcommands"]?.items ?? [] {
            visit(child, parents: here, isRoot: false, into: &entries)
        }
        let key = here.joined(separator: " ")
        if let meta = described.first(where: { $0.path == key })?.meta {
            entries.append(entry(key: key, fields: fields, meta: meta))
        }
    }

    private static func entry(key: String, fields: [String: JSONValue], meta: CommandMeta) -> Entry {
        let arguments = (fields["arguments"]?.items ?? []).compactMap { $0.objectFields }.filter { $0["shouldDisplay"]?.flag != false }
        return Entry(
            command: key,
            description: fields["abstract"]?.text ?? "",
            arguments: arguments.filter { $0["kind"]?.text == "positional" }.map {
                Entry.Argument(
                    name: $0["valueName"]?.text ?? "", required: $0["isOptional"]?.flag == false, description: $0["abstract"]?.text ?? ""
                )
            },
            options: arguments.filter { $0["kind"]?.text != "positional" && !["help", "version"].contains($0["preferredName"]?.objectFields?["name"]?.text ?? "") }.map(option),
            examples: meta.examples,
            errors: meta.allErrors.map(\.rawValue),
            destructive: meta.destructive,
            passthrough: meta.passthrough
        )
    }

    private static func option(_ fields: [String: JSONValue]) -> Entry.Option {
        let names = (fields["names"]?.items ?? []).compactMap(\.objectFields)
        let short = names.filter { $0["kind"]?.text == "short" }.compactMap { $0["name"]?.text }.map { "-\($0)" }
        let long = names.filter { $0["kind"]?.text == "long" }.compactMap { $0["name"]?.text }.map { "--\($0)" }
        let value = fields["kind"]?.text == "option" ? " <\(fields["valueName"]?.text ?? "value")>" : ""
        return Entry.Option(
            flags: (short + long).joined(separator: ", ") + value,
            description: fields["abstract"]?.text ?? "",
            default: fields["defaultValue"]?.text
        )
    }
}

extension JSONValue {
    fileprivate var text: String? {
        if case let .string(value) = self {
            return value
        }
        return nil
    }

    fileprivate var flag: Bool? {
        if case let .bool(value) = self {
            return value
        }
        return nil
    }

    fileprivate var items: [JSONValue]? {
        if case let .array(value) = self {
            return value
        }
        return nil
    }

    fileprivate var objectFields: [String: JSONValue]? {
        if case let .object(value) = self {
            return value
        }
        return nil
    }
}
