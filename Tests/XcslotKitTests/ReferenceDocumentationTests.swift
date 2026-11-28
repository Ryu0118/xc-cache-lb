import Foundation
import Testing
@testable import XcslotKit

@Suite("docs/reference.md output tables stay in step with what the commands print")
struct ReferenceDocumentationTests {
    private static var referencePath: String {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return root.appending(path: "docs/reference.md").path(percentEncoded: false)
    }

    @Test("the tables in the reference equal the generated ones; `mise run docs` rewrites them")
    func tablesAreCurrent() throws {
        let reference = try String(contentsOfFile: Self.referencePath, encoding: .utf8)
        let fresh = try Self.rendered(reference)
        if ProcessInfo.processInfo.environment["XCSLOT_UPDATE_DOCS"] == "1" {
            try fresh.write(toFile: Self.referencePath, atomically: true, encoding: .utf8)
            return
        }
        #expect(fresh == reference, "docs/reference.md output tables are stale: run `mise run docs`")
    }

    @Test("the error table in the reference lists every error code with its exit status")
    func errorTableMatchesCodes() throws {
        let reference = try String(contentsOfFile: Self.referencePath, encoding: .utf8)
        var documented: [String: Int32] = [:]
        for line in reference.split(separator: "\n") where line.hasPrefix("| `") {
            let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if cells.count >= 2, let status = Int32(cells[1]) {
                documented[cells[0].trimmingCharacters(in: CharacterSet(charactersIn: "`"))] = status
            }
        }
        let actual = Dictionary(uniqueKeysWithValues: ErrorCode.allCases.map { ($0.rawValue, $0.exitCode) })
        #expect(documented == actual)
    }

    @Test("a fully populated slots list encodes exactly the documented fields, no more and no fewer")
    func slotsListFieldsMatch() throws {
        let repository = RepositorySlots(repository: "/r", directory: "/d", slots: [
            SlotInfo(
                number: 1, path: "/p", busy: true, holder: HolderInfo(pid: 1, label: "l", seconds: 2),
                warmFor: "/w", head: "h", lastUsed: "t", bytes: 3,
            ),
        ])
        #expect(try Self.paths(of: repository) == Set(OutputDocumentation.fields(for: "slots list").map(\.path)))
    }

    @Test("a fully populated status encodes exactly the documented fields")
    func statusFieldsMatch() throws {
        let holder = HolderInfo(pid: 1, label: "l", seconds: 2)
        let slot = SlotInfo(number: 1, path: "/p", busy: true, holder: holder, warmFor: "/w", head: "h", lastUsed: "t", bytes: 3)
        let status = StatusReport(
            root: "/s", permits: PermitStatus(max: 3, holders: [holder]),
            repositories: [RepositorySlots(repository: "/r", directory: "/d", slots: [slot])],
        )
        #expect(try Self.paths(of: status) == Set(OutputDocumentation.fields(for: "status").map(\.path)))
    }

    /// The reference with every output table replaced by the generated one.
    private static func rendered(_ reference: String) throws -> String {
        var text = reference
        for command in OutputDocumentation.commands {
            let start = "<!-- output:\(command) -->"
            let end = "<!-- /output:\(command) -->"
            let from = try #require(text.range(of: start), "docs/reference.md has no \(start) block")
            let to = try #require(text.range(of: end), "docs/reference.md has no \(end) block")
            text.replaceSubrange(from.upperBound ..< to.lowerBound, with: "\n\n\(OutputDocumentation.table(for: command))\n\n")
        }
        return text
    }

    private static func paths(of value: some Encodable) throws -> Set<String> {
        let tree = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
        var found = Set<String>()
        collect(tree, prefix: "", into: &found)
        return found
    }

    private static func collect(_ value: JSONValue, prefix: String, into found: inout Set<String>) {
        guard case let .object(fields) = value else {
            return
        }
        for (name, child) in fields {
            let path = prefix + name
            found.insert(path)
            switch child {
            case .object: collect(child, prefix: path + ".", into: &found)
            case let .array(items): items.forEach { collect($0, prefix: path + "[].", into: &found) }
            default: break
            }
        }
    }
}
