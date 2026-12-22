import CacheLBKit
import Foundation
import SlotKit
import SlotTestSupport
import Testing

@Suite("Describing a worktree's inputs with real git, including what git ignores and links that point at folders")
struct ManifestBuilderTests {
    private let scratch: Scratch

    init() throws {
        scratch = try Scratch()
    }

    private func builder() -> ManifestBuilder {
        ManifestBuilder(git: scratch.git, fileManager: FileManager.default, memoPath: scratch.path.appending("memo.json"))
    }

    private func makeRepo() async throws -> String {
        let repo = try await scratch.makeRepo(["Sources/A.swift": "let a = 1\n", ".gitignore": "Frameworks/\n"])
        try scratch.write(repo, ["Frameworks/X.framework/Versions/A/X": "binary\n"])
        try FileManager.default.createSymbolicLink(atPath: repo.appending("Frameworks/X.framework/Versions/Current"), withDestinationPath: "A")
        return repo
    }

    @Test("a link that points at a folder is described by its target instead of failing the whole manifest")
    func symbolicLinksToFoldersAreDescribed() async throws {
        let repo = try await makeRepo()
        let manifest = try await builder().build(worktree: repo, includeIgnored: ["Frameworks"])
        #expect(manifest.blobs["Frameworks/X.framework/Versions/Current"] == "link:A")
        #expect(manifest.blobs["Frameworks/X.framework/Versions/A/X"]?.count == 40)
        #expect(manifest.blobs["Sources/A.swift"]?.count == 40)
    }

    @Test("a file whose size and mtime are unchanged is not read again, and a changed one is")
    func memoIsUsedUntilTheFileChanges() async throws {
        let repo = try await makeRepo()
        let first = try await builder().build(worktree: repo, includeIgnored: ["Frameworks"])
        let path = repo.appending("Frameworks/X.framework/Versions/A/X")
        // `cp -p` and `touch -r` carry the mtime to the nanosecond, which a `Date` does not.
        try await scratch.sh(repo, "cp", "-p", path, scratch.path.appending("reference"))
        try Data("BINARY\n".utf8).write(to: URL(filePath: path))
        try await scratch.sh(repo, "touch", "-r", scratch.path.appending("reference"), path)
        let same = try await builder().build(worktree: repo, includeIgnored: ["Frameworks"])
        #expect(same == first, "content with the same size and mtime is taken for unchanged, as a build tool takes it")
        try Data("a longer binary\n".utf8).write(to: URL(filePath: path))
        let changed = try await builder().build(worktree: repo, includeIgnored: ["Frameworks"])
        #expect(changed.blobs["Frameworks/X.framework/Versions/A/X"] != first.blobs["Frameworks/X.framework/Versions/A/X"])
    }

    @Test("an uncommitted edit and an untracked file get the blob id git itself would give them")
    func uncommittedFilesAreHashedLikeGit() async throws {
        let repo = try await makeRepo()
        try scratch.write(repo, ["Sources/A.swift": "let a = 2\n", "Sources/New.swift": "let n = 1\n"])
        let manifest = try await builder().build(worktree: repo, includeIgnored: [])
        let expected = try await scratch.sh(repo, "git", "hash-object", "Sources/A.swift").trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(manifest.blobs["Sources/A.swift"] == expected)
        #expect(manifest.blobs["Sources/New.swift"]?.count == 40)
    }

    @Test("a repository checked out at a gitlink that .gitmodules does not name is described by its files")
    func gitlinkWithoutGitmodules() async throws {
        let repo = try await makeRepo()
        let vendored = try await scratch.makeRepo(["V.swift": "let v = 1\n"], name: "vendored")
        try await scratch.sh(repo, "git", "clone", "-q", vendored, "Vendor/lib")
        try await scratch.gitCommit(repo, "add", "Vendor/lib")
        try await scratch.gitCommit(repo, "commit", "-q", "-m", "gitlink")

        let clean = try await builder().build(worktree: repo, includeIgnored: [])
        #expect(clean.blobs["Vendor/lib/V.swift"]?.count == 40)
        #expect(clean.blobs["Vendor/lib"] == nil)

        try scratch.write(repo, ["Vendor/lib/V.swift": "let v = 22\n"])
        let edited = try await builder().build(worktree: repo, includeIgnored: [])
        #expect(edited.blobs["Vendor/lib/V.swift"] != clean.blobs["Vendor/lib/V.swift"])
    }

    @Test("a gitlink whose repository is not checked out is left out instead of failing the whole manifest")
    func gitlinkNotCheckedOut() async throws {
        let repo = try await makeRepo()
        let head = try await scratch.head(repo)
        try await scratch.sh(repo, "git", "update-index", "--add", "--cacheinfo", "160000,\(head),Vendor/lib")
        try FileManager.default.createDirectory(atPath: repo.appending("Vendor/lib"), withIntermediateDirectories: true)

        let manifest = try await builder().build(worktree: repo, includeIgnored: [])
        #expect(manifest.blobs["Vendor/lib"] == nil)
        #expect(manifest.blobs["Sources/A.swift"]?.count == 40)
    }
}
