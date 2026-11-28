import Foundation
import XcslotTestSupport
@testable import XcslotCLI
@testable import XcslotKit
import Testing

@Suite("The entry point: parsing, exit statuses and where output goes")
struct EntryPointTests {
    private let scratch: Scratch
    private let recording = RecordingOutput()

    init() throws {
        scratch = try Scratch()
    }

    private func run(_ arguments: [String], terminal: Bool = false) async -> Int32 {
        let context = CLITestContext.make(output: recording, home: scratch.path, isTerminal: terminal)
        return await XcslotEntryPoint.run(arguments: arguments, context: context)
    }

    private var errorJSON: [String: Any] {
        let line = recording.stderr.split(separator: "\n").last.map(String.init) ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]) ?? [:]
    }

    @Test("--version and -v print the version and succeed")
    func version() async {
        #expect(await run(["--version"]) == 0)
        #expect(recording.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == XcslotVersion.current)
        let short = RecordingOutput()
        let code = await XcslotEntryPoint.run(arguments: ["-v"], context: CLITestContext.make(output: short, home: scratch.path))
        #expect(code == 0)
        #expect(short.stdout == recording.stdout || short.stdout.contains(XcslotVersion.current))
    }

    @Test("--help prints the help on stdout and succeeds")
    func help() async {
        #expect(await run(["run", "--help"]) == 0)
        #expect(recording.stdout.contains("Examples:"))
        #expect(recording.stdout.contains("--products-to"))
        #expect(recording.stderr.isEmpty)
    }

    @Test("an unknown command is a usage error on stderr with a next hint, and stdout stays empty")
    func usageError() async {
        #expect(await run(["slots", "bogus"]) == 101)
        #expect(recording.stdout.isEmpty)
        let error = errorJSON["error"] as? [String: Any]
        #expect(error?["code"] as? String == "usage_error")
        #expect(error?["retryable"] as? Bool == false)
    }

    @Test("an option value that is not a whole number is a usage error")
    func badNumber() async {
        #expect(await run(["run", "--wait", "-1", "--", "true"]) == 101)
        #expect(await run(["run", "--wait", "soon", "--", "true"]) == 101)
    }

    @Test("a wrapped command with no arguments is a usage error that shows an example")
    func emptyWrapped() async {
        #expect(await run(["run"]) == 101)
        let hint = (errorJSON["error"] as? [String: Any])?["hint"] as? String
        #expect(hint == "xcslot run -- swift build")
    }

    @Test("the catalog prints as one JSON document with the version")
    func catalog() async throws {
        #expect(await run(["commands"]) == 0)
        let json = try #require(try JSONSerialization.jsonObject(with: Data(recording.stdout.utf8)) as? [String: Any])
        let data = try #require(json["data"] as? [String: Any])
        #expect(data["version"] as? String == XcslotVersion.current)
        #expect((data["commands"] as? [Any])?.count == 10)
    }

    @Test("the skill prints as it is, and installs where asked")
    func skill() async throws {
        #expect(await run(["skill"]) == 0)
        #expect(recording.stdout.trimmingCharacters(in: .newlines) == AgentSkill.text.trimmingCharacters(in: .newlines))

        let target = scratch.path.appending("skills")
        let installed = RecordingOutput()
        let code = await XcslotEntryPoint.run(
            arguments: ["skill", "install", "--dir", target], context: CLITestContext.make(output: installed, home: scratch.path)
        )
        #expect(code == 0)
        #expect(scratch.read(target, "xcslot/SKILL.md") == AgentSkill.text)
        #expect(!FileManager.default.fileExists(atPath: scratch.path.appending("slots")))
    }

    @Test("with no subcommand the help is printed and the status is a usage error")
    func noSubcommand() async {
        #expect(await run([]) == 101)
        #expect(recording.stdout.contains("USAGE"))
    }
}
