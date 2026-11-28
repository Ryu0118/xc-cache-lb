import Foundation
@testable import XcslotCLI
@testable import XcslotKit
import Testing

@Suite("The skill that ships in the binary matches the file and the commands it shows exist")
struct AgentSkillTests {
    private static var skillFile: String {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return root.appending(path: "skills/xcslot/SKILL.md").path(percentEncoded: false)
    }

    @Test("the embedded text is exactly skills/xcslot/SKILL.md")
    func embeddedEqualsFile() throws {
        let file = try String(contentsOfFile: Self.skillFile, encoding: .utf8)
        #expect(AgentSkill.text == file)
        #expect(AgentSkill.text.contains("name: xcslot"))
    }

    @Test("every bash line in the skill is a real xcslot command whose own options exist in the catalog")
    func examplesAreRealCommands() throws {
        let entries = try CommandCatalog().entries()
        let blocks = AgentSkill.text.components(separatedBy: "```bash\n").dropFirst().compactMap { $0.components(separatedBy: "```").first }
        let lines = blocks.flatMap { $0.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) } }.filter { !$0.isEmpty }
        #expect(lines.count > 4)
        for line in lines {
            let words = line.split(separator: " ").map(String.init)
            #expect(words.first == "xcslot", "\(line) must start with xcslot")
            let rest = words.dropFirst().joined(separator: " ")
            let entry = entries.filter { rest.hasPrefix($0.command) }.max { $0.command.count < $1.command.count }
            #expect(entry != nil, "\(line) names no command")
            let own = WrappedCommandSplitter.split(Array(words.dropFirst()))
            let end = own.firstIndex(of: "--") ?? own.count
            let known = Set((entry?.options ?? []).flatMap { $0.flags.split(whereSeparator: { " ,".contains($0) }).map(String.init) })
            for word in own[..<end] where word.hasPrefix("--") {
                #expect(word == "--json" || known.contains(word), "\(word) in: \(line)")
            }
        }
    }
}
