import Foundation
import Testing

/// Real xcodebuild, real APFS clones: minutes, not seconds, so it runs only where asked (the macOS CI job).
private let enabled = ProcessInfo.processInfo.environment["XCSLOT_E2E"] == "1"

@Suite("With real xcodebuild, a build starts from the saved cache that suits it", .enabled(if: enabled))
struct CacheChoiceE2ETests {
    private static let package = """
    // swift-tools-version:5.9
    import PackageDescription
    let package = Package(
      name: "demo",
      products: [.library(name: "Greeter", type: .dynamic, targets: ["Greeter"])],
      targets: [.target(name: "Greeter"), .executableTarget(name: "demo", dependencies: ["Greeter"])]
    )

    """
    private static let build = ["xcodebuild", "-scheme", "demo-Package", "-destination", "platform=macOS", "build"]
    private static let plan = ["plan", "-scheme", "demo-Package", "-destination", "platform=macOS", "build"]

    private func compiled(_ output: String) -> Int {
        output.split(separator: "\n").filter { $0.hasPrefix("SwiftCompile ") }.count
    }

    private func knowledge(home: String) throws -> [String: Any] {
        let root = home + "/lb"
        let folder = try #require(try FileManager.default.contentsOfDirectory(atPath: root).first { FileManager.default.fileExists(atPath: "\(root)/\($0)/knowledge.json") })
        let data = try #require(FileManager.default.contents(atPath: "\(root)/\(folder)/knowledge.json"))
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func chosen(_ plan: BinaryResult) throws -> String? {
        let line = try #require(plan.stdout.split(separator: "\n").last)
        let data = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])["data"] as? [String: Any]
        let options = try #require(data?["options"] as? [[String: Any]])
        return (options.first { $0["chosen"] as? Bool == true }?["candidateWorktree"] as? String)?.split(separator: "/").last.map(String.init)
    }

    @Test("B reuses A's cache, A's cache survives for A's rebuild, and C and D each pick the closer of the two")
    func cachesAreChosenAndKept() async throws {
        let workspace = try Workspace()
        let repo = try await workspace.makeRepo([
            "Package.swift": Self.package,
            "Sources/demo/main.swift": "import Greeter\nprint(greeting(\"slot\"))\n",
            "Sources/Greeter/Greeter.swift": "public func greeting(_ name: String) -> String { \"hello, \" + name }\n",
            ".gitignore": ".build/\n",
        ], name: "demo")
        let home = workspace.path + "/home"
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        let lb = CacheLBBinary(home: home)
        let a = try await workspace.addWorktree(repo, "a")
        let b = try await workspace.addWorktree(repo, "b")

        let cold = try await lb.run(Self.build, in: a)
        #expect(cold.code == 0, "\(cold.stdout.suffix(2000))")
        #expect(compiled(cold.stdout) > 0)

        // What the build's log taught: with the slot under /private/var and the worktree under /var, a path that did not
        // match would leave this empty and every estimate would silently use the folder fallback.
        let learned = try knowledge(home: home)
        #expect((learned["fileTargets"] as? [String: String])?["Sources/Greeter/Greeter.swift"] == "Greeter")
        #expect(!((learned["dependencies"] as? [String: Any])?.isEmpty ?? true))

        try workspace.write(b, ["Sources/Greeter/Greeter.swift": "public func greeting(_ name: String) -> String { \"good day, \" + name }\n"])
        let reused = try await lb.run(Self.build, in: b)
        #expect(reused.code == 0)
        #expect(compiled(reused.stdout) > 0)
        #expect(compiled(reused.stdout) < compiled(cold.stdout))

        let again = try await lb.run(Self.build, in: a)
        #expect(again.code == 0)
        #expect(compiled(again.stdout) == 0, "B's build must not have changed A's cache: \(again.stderr)")
        #expect(again.stderr.contains("restored candidate"))

        let c = try await workspace.addWorktree(repo, "c")
        try workspace.write(c, [
            "Sources/Greeter/Greeter.swift": "public func greeting(_ name: String) -> String { \"good day, \" + name }\n",
            "Sources/demo/main.swift": "import Greeter\nprint(greeting(\"c\"))\n",
        ])
        #expect(try await chosen(lb.run(Self.plan, in: c)) == "b")
        let withB = try await lb.run(Self.build, in: c)
        #expect(withB.code == 0)
        #expect(compiled(withB.stdout) < compiled(cold.stdout))

        let d = try await workspace.addWorktree(repo, "d")
        try workspace.write(d, ["Sources/demo/main.swift": "import Greeter\nprint(greeting(\"d\"))\n"])
        #expect(try await chosen(lb.run(Self.plan, in: d)) == "a")
        let withA = try await lb.run(Self.build, in: d)
        #expect(withA.code == 0)
        #expect(compiled(withA.stdout) < compiled(cold.stdout))
    }
}
