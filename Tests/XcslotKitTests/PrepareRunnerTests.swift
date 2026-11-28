import Foundation
import Synchronization
import Testing
@testable import XcslotKit
import XcslotTestSupport

@Suite("Prepare steps run when their inputs change, and unchanged output keeps its mtime")
struct PrepareRunnerTests {
    private let old = Date(timeIntervalSince1970: 1_577_836_800)
    private let runner = PrepareRunner(fileManager: FileManager.default, reporter: RecordingReporter())

    private func mtime(_ path: String) throws -> Date {
        try #require(FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
    }

    private func step(_ root: String, name: String = "generate", input: String = "project.yml", outputs: [String] = ["*.proj"]) -> PrepareStep {
        PrepareStep(name: name, argv: ["gen"], directory: root, inputs: [root.appending(input)], outputs: outputs)
    }

    @Test("a step runs when its inputs change, and generated files rewritten identically keep their mtime")
    func rerunsOnChange() async throws {
        let scratch = try TemporaryDirectory()
        let root = scratch.path
        try scratch.write(["project.yml": "v1"])
        let runs = Mutex(0)
        let generate: PrepareRunner.Execute = { _, _ in
            runs.withLock { $0 += 1 }
            let current = String(decoding: FileManager.default.contents(atPath: root.appending("project.yml")) ?? Data(), as: UTF8.self)
            try scratch.write(["App.proj/stable.txt": "same", "App.proj/derived.txt": current])
            return 0
        }
        var state = SlotState()
        #expect(try await runner.run([step(root)], state: &state, execute: generate) == ["generate"])
        #expect(try await runner.run([step(root)], state: &state, execute: generate).isEmpty)

        for name in ["stable.txt", "derived.txt"] {
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: root.appending("App.proj", name))
        }
        try scratch.write(["project.yml": "v2"])
        #expect(try await runner.run([step(root)], state: &state, execute: generate) == ["generate"])
        #expect(try mtime(root.appending("App.proj/stable.txt")) == old)
        #expect(try mtime(root.appending("App.proj/derived.txt")) != old)
        #expect(runs.withLock { $0 } == 2)
    }

    @Test("a failing step is prepare_failed with its name and exit code")
    func failure() async throws {
        let scratch = try TemporaryDirectory()
        try scratch.write(["project.yml": "v1"])
        var state = SlotState()
        let error = await #expect(throws: XcslotError.self) {
            try await runner.run([step(scratch.path, name: "broken")], state: &state) { _, _ in 3 }
        }
        #expect(error?.code == .prepareFailed)
        #expect(error?.details == ["step": .string("broken"), "exitCode": .int(3)])
    }

    @Test("a step that rewrites its own input is done for the input it was given and for the one it left")
    func rewritesOwnInput() async throws {
        let scratch = try TemporaryDirectory()
        let root = scratch.path
        try scratch.write(["deps.lock": "resolved by someone else"])
        let resolve = step(root, name: "resolve", input: "deps.lock", outputs: [])
        let runs = Mutex(0)
        let execute: PrepareRunner.Execute = { _, _ in
            runs.withLock { $0 += 1 }
            try scratch.write(["deps.lock": "resolved here"])
            return 0
        }
        var state = SlotState()
        #expect(try await runner.run([resolve], state: &state, execute: execute) == ["resolve"])
        #expect(try await runner.run([resolve], state: &state, execute: execute).isEmpty)

        // The next worktree still holds the lock file as it was committed.
        try scratch.write(["deps.lock": "resolved by someone else"])
        #expect(try await runner.run([resolve], state: &state, execute: execute).isEmpty)

        try scratch.write(["deps.lock": "a new dependency"])
        #expect(try await runner.run([resolve], state: &state, execute: execute) == ["resolve"])
        #expect(runs.withLock { $0 } == 2)
    }
}
