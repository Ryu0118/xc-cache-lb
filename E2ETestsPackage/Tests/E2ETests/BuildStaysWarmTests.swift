import Foundation
import Testing

/// Real xcodebuild, real APFS clones: minutes, not seconds, so it runs only where asked (the macOS CI job).
private let enabled = ProcessInfo.processInfo.environment["XCSLOT_E2E"] == "1"

@Suite("With real xcodebuild, a fresh worktree builds warm", .enabled(if: enabled))
struct BuildStaysWarmTests {
    private static let package = """
    // swift-tools-version:5.9
    import PackageDescription
    let package = Package(
      name: "demo",
      products: [.library(name: "Greeter", type: .dynamic, targets: ["Greeter"])],
      targets: [.target(name: "Greeter"), .executableTarget(name: "demo", dependencies: ["Greeter"])]
    )

    """
    private static let greeter = """
    public func greeting(_ name: String) -> String {
      let text = "hello, " + name
      return text
    }

    """
    private static let build = ["xcodebuild", "-scheme", "demo-Package", "-destination", "platform=macOS", "build"]

    private func compiled(_ output: String) -> Int {
        output.split(separator: "\n").filter { $0.hasPrefix("SwiftCompile ") }.count
    }

    @Test("a fresh worktree compiles nothing, an edit compiles, a diagnostic names the worktree, products debug correctly")
    func warmBuild() async throws {
        let workspace = try Workspace()
        let repo = try await workspace.makeRepo([
            "Package.swift": Self.package,
            "Sources/demo/main.swift": "import Greeter\nprint(greeting(\"slot\"))\n",
            "Sources/Greeter/Greeter.swift": Self.greeter,
            ".gitignore": ".build/\nout/\n",
        ], name: "demo")
        let home = workspace.path + "/home"
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        let xcslot = XcslotBinary(home: home)
        let first = try await workspace.addWorktree(repo, "first")
        let second = try await workspace.addWorktree(repo, "second")

        let cold = try await xcslot.run(Self.build, in: first)
        #expect(cold.code == 0, "\(cold.stdout.suffix(2000))")
        #expect(compiled(cold.stdout) > 0)

        let warm = try await xcslot.run(Self.build, in: second)
        #expect(warm.code == 0)
        #expect(compiled(warm.stdout) == 0)
        #expect(warm.stderr.contains("slot 1: synced 0 changed files"))

        try workspace.write(second, ["Sources/Greeter/Greeter.swift": Self.greeter.replacingOccurrences(of: "hello", with: "good day")])
        let edited = try await xcslot.run(Self.build, in: second)
        #expect(edited.code == 0)
        #expect(compiled(edited.stdout) > 0)

        let out = try await xcslot.run(["xcodebuild", "--products-to", "out"] + Self.build.dropFirst(), in: second)
        #expect(out.code == 0)
        let config = try #require(try FileManager.default.contentsOfDirectory(atPath: second + "/out").first { $0.hasPrefix("Debug") })
        let binary = "\(second)/out/\(config)/demo"
        #expect(try await workspace.sh(second, binary) == "good day, slot\n")
        let resources = "\(binary).dSYM/Contents/Resources"
        let plist = try #require(try FileManager.default.contentsOfDirectory(atPath: resources).first { $0.hasSuffix(".plist") })
        #expect(try String(contentsOfFile: "\(resources)/\(plist)", encoding: .utf8).contains(second))

        // A bundle's dSYM sits beside it: a file added inside a signed bundle breaks its seal.
        let framework = "\(second)/out/\(config)/PackageFrameworks/Greeter.framework"
        #expect(FileManager.default.fileExists(atPath: "\(framework).dSYM/Contents/Resources/DWARF/Greeter"))
        let inside = FileManager.default.subpaths(atPath: framework) ?? []
        #expect(!inside.contains { $0.contains(".dSYM") })

        try workspace.write(second, ["Sources/Greeter/Greeter.swift": Self.greeter + "let broken: Int = \"oops\"\n"])
        let failed = try await xcslot.run(Self.build, in: second)
        #expect(failed.code == 65)
        let diagnostics = (failed.stdout + failed.stderr).split(separator: "\n").filter { $0.contains(": error:") }
        #expect(diagnostics.first?.hasPrefix("\(second)/Sources/Greeter/Greeter.swift:5:19: error:") == true)

        // The slot has since been rebuilt from a broken tree; the handed-out binary must still debug by worktree paths.
        let lldb = try await workspace.sh(
            second, "xcrun", "lldb", "-b", "-o", "breakpoint set --file \(second)/Sources/Greeter/Greeter.swift --line 2", binary,
        )
        #expect(lldb.range(of: #"Breakpoint 1: where = demo`.*Greeter\.swift:2"#, options: .regularExpression) != nil)
        #expect(FileManager.default.fileExists(atPath: home + "/slots"))
    }
}
