import Foundation
import Testing

@Suite("The compiled binary behaves in a pipeline")
struct ReaderClosesTests {
    @Test("a reader that stops early, like head, ends nothing: the wrapped command finishes and its exit code comes back")
    func headDoesNotKillTheCommand() async throws {
        let workspace = try Workspace()
        let repo = try await workspace.makeRepo(["A.swift": "a"], name: "app")
        let home = workspace.path + "/home"
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        let binary = XcslotBinary.path
        let env = ["XCSLOT_HOME": home + "/slots", "XCSLOT_CONFIG": home + "/c.json", "HOME": home]
        func piped(_ redirect: String) async throws -> (code: Int, out: String, err: String) {
            let script = "set -o pipefail; '\(binary)' run -- sh -c 'seq 1 200000; exit 3' \(redirect)| head -1"
            let result = try await workspace.shell(script, in: repo, environment: env)
            return (result.code, result.out, result.err)
        }
        let stdoutOnly = try await piped("")
        #expect(stdoutOnly.out == "1\n")
        #expect(!stdoutOnly.err.contains("EPIPE"))
        #expect(stdoutOnly.code == 3)
        #expect(try await piped("2>&1 ").code == 3)
    }

    @Test("the compiled binary starts, reports its version and prints the catalog as one JSON document")
    func versionAndCatalog() async throws {
        let workspace = try Workspace()
        let xcslot = XcslotBinary(home: workspace.path)
        let version = try await xcslot.run(["--version"], in: workspace.path)
        #expect(version.stdout.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".").count == 3)
        let catalog = try await xcslot.run(["commands"], in: workspace.path)
        let json = try #require(try JSONSerialization.jsonObject(with: Data(catalog.stdout.utf8)) as? [String: Any])
        #expect(json["ok"] as? Bool == true)
        #expect(((json["data"] as? [String: Any])?["commands"] as? [Any])?.count == 10)
        #expect(try await xcslot.run(["skill"], in: workspace.path).stdout.contains("name: xcslot"))
    }
}
