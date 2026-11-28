import Foundation
import Testing

@Suite("Which saved cache a build starts from, with real git, real clones and a fake xcodebuild")
struct CacheChoiceTests {
    private let harness: LBHarness

    init() throws {
        harness = try LBHarness()
    }

    @Test("a first build compiles everything and is saved; the same build again compiles nothing")
    func coldThenWarm() async throws {
        let repo = try await harness.makeRepo()
        let first = await harness.build(in: repo)
        #expect(first.code == 0)
        #expect(first.compiled.count == 4)
        #expect(first.stderr.contains("starting cold"))
        #expect(first.stderr.contains("saved as candidate"))
        let second = await harness.build(in: repo)
        #expect(second.compiled.isEmpty)
        #expect(second.stderr.contains("still holds candidate"))
    }

    @Test("B starts from A's cache and A's cache stays as it was, so A can start from it again")
    func otherWorktreeDoesNotOverwriteTheOriginal() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let original = try #require(harness.candidateIDs().first)
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, ["Sources/Lib/F1.swift": "let f1 = 100\n"])
        let built = await harness.build(in: b)
        #expect(built.compiled.map { $0.contains("/Sources/Lib/F1.swift") } == [true])
        #expect(try harness.candidateIDs().count == 2)
        #expect(try harness.candidateFile(original, "src/Sources/Lib/F1.swift") == "let f1 = 1\n")
        let again = await harness.build(in: repo)
        #expect(again.compiled.isEmpty)
        #expect(again.stderr.contains("restored candidate \(original)"))
    }

    @Test("C picks whichever of A and B is closer, and a build closer to A picks A")
    func closerOfTwoCandidates() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, ["Sources/Lib/F1.swift": "let f1 = 100\n"])
        _ = await harness.build(in: b)

        let c = try await harness.scratch.addWorktree(repo, "c")
        try harness.scratch.write(c, ["Sources/Lib/F1.swift": "let f1 = 100\n", "Sources/Lib/F3.swift": "let f3 = 300\n"])
        #expect(try await harness.chosenWorktree(for: c) == "b")
        #expect(await harness.build(in: c).compiled.count == 1)

        let d = try await harness.scratch.addWorktree(repo, "d")
        try harness.scratch.write(d, ["Sources/Lib/F4.swift": "let f4 = 400\n"])
        #expect(try await harness.chosenWorktree(for: d) == "app")
        #expect(await harness.build(in: d).compiled.count == 1)
    }

    @Test("a candidate built under another configuration is not an option, however close its files")
    func otherConfigurationIsExcluded() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo, ["-configuration", "Debug"])
        let plan = await harness.run(["plan", "-scheme", "Lib", "-configuration", "Release", "build"], in: repo)
        let options = try #require(plan.data?["options"] as? [[String: Any]])
        #expect(!options.isEmpty)
        #expect(options.allSatisfy { $0["candidate"] == nil })
        let released = await harness.build(in: repo, ["-configuration", "Release"])
        #expect(released.compiled.count == 4)
    }

    @Test("uncommitted and untracked changes decide: the candidate with the same edits wins and compiles nothing")
    func uncommittedAndUntrackedCount() async throws {
        let repo = try await harness.makeRepo()
        _ = await harness.build(in: repo)
        let edits = ["Sources/Lib/F1.swift": "let f1 = 100\n", "Sources/Lib/New.swift": "let new = 1\n"]
        let b = try await harness.scratch.addWorktree(repo, "b")
        try harness.scratch.write(b, edits)
        _ = await harness.build(in: b)
        let c = try await harness.scratch.addWorktree(repo, "c")
        try harness.scratch.write(c, edits)
        #expect(try await harness.chosenWorktree(for: c) == "b")
        #expect(await harness.build(in: c).compiled.isEmpty)
    }
}
