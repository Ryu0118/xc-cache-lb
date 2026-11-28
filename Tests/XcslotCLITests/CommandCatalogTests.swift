import Foundation
import Testing
@testable import XcslotCLI
@testable import XcslotKit

@Suite("The command catalog agents read, derived from the parser itself")
struct CommandCatalogTests {
    private let entries: [CommandCatalog.Entry]

    init() throws {
        entries = try CommandCatalog().entries()
    }

    @Test("every command of the tool is in the catalog, in registration order")
    func listsEveryCommand() {
        #expect(entries.map(\.command) == [
            "xcodebuild", "run", "slots list", "slots remove", "slots prune",
            "status", "doctor", "commands", "skill print", "skill install",
        ])
    }

    @Test("every command has examples and declares only known error codes")
    func examplesAndErrors() {
        for entry in entries {
            #expect(!entry.examples.isEmpty, "\(entry.command) needs an example")
            #expect(entry.errors.allSatisfy { ErrorCode(rawValue: $0) != nil }, "\(entry.command) names an unknown error")
            #expect(entry.errors.contains("usage_error") && entry.errors.contains("internal_error"))
        }
    }

    @Test("every read-only command a next hint may name exists in the catalog")
    func nextHintsExist() {
        let commands = entries.map(\.command)
        for path in ReadOnlyCommand.allCases {
            #expect(commands.contains(path.rawValue))
        }
    }

    @Test("the options come from the parser: xcodebuild offers xcslot's own five and nothing of xcodebuild's")
    func optionsFromParser() throws {
        let xcodebuild = try #require(entries.first { $0.command == "xcodebuild" })
        let flags = xcodebuild.options.flatMap { $0.flags.split(whereSeparator: { " ,".contains($0) }).map(String.init) }
        for own in ["--products-to", "--no-dsym", "--wait", "--no-wait", "--slots", "--from"] {
            #expect(flags.contains(own))
        }
        #expect(!flags.contains("--version") && !flags.contains("--help"))
        #expect(xcodebuild.passthrough)
        #expect(try #require(entries.first { $0.command == "slots remove" }).destructive)
    }
}
