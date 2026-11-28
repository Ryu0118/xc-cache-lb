import Foundation
import ProcessRunning
import Subprocess
import System
import Testing
import XcslotTestSupport

@Suite("The Claude Code hook that sends xcodebuild through xcslot")
struct HookTests {
    private let scratch: Scratch

    init() throws {
        scratch = try Scratch()
    }

    private static var hookPath: String {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "hooks/xcodebuild.sh").path(percentEncoded: false)
    }

    private func pathWithXcslot() throws -> String {
        let bin = scratch.path.appending("bin")
        try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: bin.appending("xcslot"), contents: Data("#!/bin/sh\n".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.appending("xcslot"))
        return "\(bin):/usr/bin:/bin"
    }

    /// The command the hook hands back to the agent, or nil when it lets the command run.
    private func hook(_ command: String, cwd: String? = nil, path: String? = nil, environment: [String: String] = [:]) async throws -> String? {
        var directory = cwd
        if directory == nil {
            directory = try await scratch.makeRepo(["A.swift": "a"], name: "app-\(UUID().uuidString)")
        }
        let payload = try JSONSerialization.data(withJSONObject: ["cwd": directory ?? "", "tool_name": "Bash", "tool_input": ["command": command]])
        var variables = try ["PATH": path ?? pathWithXcslot()]
        variables.merge(environment) { _, new in new }
        let result = try await ProcessRunner().run(
            .path(FilePath(Self.hookPath)),
            arguments: [],
            environment: .custom(Dictionary(uniqueKeysWithValues: variables.map { (Environment.Key(rawValue: $0.key)!, $0.value) })),
            workingDirectory: nil,
            platformOptions: PlatformOptions(),
            input: .string(String(decoding: payload, as: UTF8.self)),
            output: .string(limit: 1 << 20),
            error: .discarded,
        )
        #expect(result.terminationStatus == .exited(0))
        let out = result.standardOutput
        guard !out.isEmpty else {
            return nil
        }
        let parsed = try #require(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
        let decision = try #require(parsed["hookSpecificOutput"] as? [String: Any])
        #expect(decision["hookEventName"] as? String == "PreToolUse")
        #expect(decision["permissionDecision"] as? String == "deny")
        let reason = try #require(decision["permissionDecisionReason"] as? String)
        let start = try #require(reason.range(of: "warm slot: "))
        let end = try #require(reason.range(of: "\nRun it unchanged"))
        return String(reason[start.upperBound ..< end.lowerBound])
    }

    /// The hook reads its input with macOS's plutil; elsewhere it lets every command run.
    @Test("the hook puts xcslot in front of xcodebuild wherever a command starts")
    func rewrites() async throws {
        #expect(try await hook("xcodebuild -scheme App build") == "xcslot xcodebuild -scheme App build")
        #expect(try await hook("cd ios && NSUnbufferedIO=YES xcodebuild -scheme App build | xcbeautify")
            == "cd ios && NSUnbufferedIO=YES xcslot xcodebuild -scheme App build | xcbeautify")
        #expect(try await hook("set -o pipefail; xcrun xcodebuild test") == "set -o pipefail; xcslot xcodebuild test")
        #expect(try await hook("xcodebuild clean\nxcodebuild build") == "xcslot xcodebuild clean\nxcslot xcodebuild build")
    }

    @Test("the hook leaves everything else alone")
    func leavesOthers() async throws {
        #expect(try await hook("xcslot xcodebuild build") == nil)
        #expect(try await hook("tail -n 50 xcodebuild.log") == nil)
        #expect(try await hook("echo xcodebuild") == nil)
        #expect(try await hook("swift build") == nil)
        #expect(try await hook("xcodebuild build", cwd: scratch.path) == nil)
        #expect(try await hook("xcodebuild build", path: "/usr/bin:/bin") == nil)
        #expect(try await hook("xcodebuild build", environment: ["XCSLOT_HOOK": "0"]) == nil)
        #expect(try await hook("xcodebuild build", environment: ["XCSLOT_DERIVED_DATA": "/slot/DerivedData"]) == nil)
    }
}
