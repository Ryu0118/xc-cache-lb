import Foundation
import Testing
@testable import XcslotKit
import XcslotTestSupport

@Suite("Mirroring a worktree into a slot with real git and real files")
struct TreeMirrorTests {
    private let old = Date(timeIntervalSince1970: 1_577_836_800)

    private func mtime(_ path: String) throws -> Date {
        try #require(FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)
    }

    private func age(_ paths: [String]) throws {
        for path in paths {
            try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: path)
        }
    }

    @Test("sync rewrites only files whose content differs, so every other file keeps its mtime")
    func keepsMtimes() async throws {
        let scratch = try Scratch()
        let repo = try await scratch.makeRepo(["A.swift": "a", "B.swift": "b", "Dir/C.swift": "c", ".gitignore": "*.xcconfig\nbuild/\n"])
        let slot = try await scratch.makeSlot(repo)
        try age(["A.swift", "B.swift", "Dir/C.swift"].map { slot.source.appending($0) })

        let fresh = try await scratch.addWorktree(repo, "fresh")
        try scratch.write(fresh, ["B.swift": "b changed", "New.swift": "n", "Local.xcconfig": "X = 1", "build/out.o": "ignored"])
        try scratch.write(fresh, ["out/Products/.xcslot-products": "", "out/Products/Debug/App.app/App": "binary"])
        try await scratch.sh(fresh, "rm", "Dir/C.swift")
        try FileManager.default.createSymbolicLink(atPath: fresh.appending("Link.swift"), withDestinationPath: "A.swift")
        try FileManager.default.createDirectory(atPath: fresh.appending("nested"), withIntermediateDirectories: true)
        try await scratch.sh(fresh.appending("nested"), "git", "init", "-q")
        try scratch.write(fresh.appending("nested"), ["x.txt": "x"])

        let mirror = TreeMirror(git: scratch.git, fileManager: FileManager.default)
        var state = SlotState()
        let head = try await scratch.head(fresh)
        let result = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: ["*.xcconfig"])
        #expect(result == SyncResult(files: 6, changed: 4, removed: 1))
        #expect(try mtime(slot.source.appending("A.swift")) == old)
        #expect(try mtime(slot.source.appending("B.swift")) != old)
        #expect(scratch.read(slot.source, "B.swift") == "b changed")
        #expect(scratch.read(slot.source, "Local.xcconfig") == "X = 1")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: slot.source.appending("Link.swift")) == "A.swift")
        for gone in ["Dir/C.swift", "build/out.o", "nested", "out"] {
            #expect(!FileManager.default.fileExists(atPath: slot.source.appending(gone)), "\(gone) must not be mirrored")
        }

        let again = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: ["*.xcconfig"])
        #expect(again == SyncResult(files: 6, changed: 0, removed: 0))

        try await scratch.sh(fresh, "rm", "Local.xcconfig")
        let removed = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: ["*.xcconfig"])
        #expect(removed.removed == 1)
        #expect(!FileManager.default.fileExists(atPath: slot.source.appending("Local.xcconfig")))
    }

    @Test("sync follows a path changing kind, a case-only rename and a mode change, and never writes outside the slot")
    func followsKindChanges() async throws {
        let scratch = try Scratch()
        let outside = scratch.path.appending("outside")
        try scratch.write(outside, ["a.txt": "keep"])
        let repo = try await scratch.makeRepo(["A.swift": "a", "gen.sh": "echo", "foo": "file", "dir/x": "x"])
        let slot = try await scratch.makeSlot(repo)
        let fresh = try await scratch.addWorktree(repo, "fresh")
        try FileManager.default.createSymbolicLink(atPath: fresh.appending("lib"), withDestinationPath: outside)
        let mirror = TreeMirror(git: scratch.git, fileManager: FileManager.default)
        var state = SlotState()
        let head = try await scratch.head(fresh)
        _ = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: [])
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: slot.source.appending("lib")) == outside)
        try age([slot.source.appending("gen.sh")])

        try await scratch.sh(fresh, "rm", "lib", "foo")
        try await scratch.sh(fresh, "rm", "-r", "dir")
        try scratch.write(fresh, ["lib/a.txt": "new", "foo/bar": "bar", "dir": "now a file"])
        try await scratch.sh(fresh, "git", "mv", "A.swift", "a.swift")
        try await scratch.sh(fresh, "chmod", "+x", "gen.sh")
        _ = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: [])

        #expect(scratch.read(outside, "a.txt") == "keep")
        #expect(scratch.read(slot.source, "lib/a.txt") == "new")
        #expect(scratch.read(slot.source, "foo/bar") == "bar")
        #expect(scratch.read(slot.source, "dir") == "now a file")
        let names = try FileManager.default.contentsOfDirectory(atPath: slot.source).filter { $0.lowercased() == "a.swift" }
        #expect(names == ["a.swift"])
        #expect(scratch.read(slot.source, "a.swift") == "a")
        let mode = try #require(FileManager.default.attributesOfItem(atPath: slot.source.appending("gen.sh"))[.posixPermissions] as? Int)
        #expect(mode & 0o111 != 0)
        #expect(try mtime(slot.source.appending("gen.sh")) == old)

        let settled = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: [])
        #expect(settled.changed == 0 && settled.removed == 0)
    }

    @Test("a folder sync cannot read fails as sync_failed, not as an internal error")
    func unreadableFolder() async throws {
        let scratch = try Scratch()
        let repo = try await scratch.makeRepo(["Locked/A.swift": "a"])
        let slot = try await scratch.makeSlot(repo)
        let worktree = try await scratch.addWorktree(repo, "task-1")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: worktree.appending("Locked"))
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: worktree.appending("Locked")) }
        var state = SlotState()
        let error = await #expect(throws: XcslotError.self) {
            try await TreeMirror(git: scratch.git, fileManager: FileManager.default)
                .sync(top: worktree, head: scratch.head(worktree), slotSource: slot.source, state: &state, includeIgnored: [])
        }
        #expect(error?.code == .syncFailed)
    }

    @Test("files a command wrote in the slot return to the worktree; a file both sides changed is left alone")
    func writeBack() async throws {
        let scratch = try Scratch()
        let repo = try await scratch.makeRepo(["A.swift": "a", "Package.resolved": "{}", "Edited.swift": "e"])
        let slot = try await scratch.makeSlot(repo)
        let fresh = try await scratch.addWorktree(repo, "fresh")
        let mirror = TreeMirror(git: scratch.git, fileManager: FileManager.default)
        var state = SlotState()
        let head = try await scratch.head(fresh)
        _ = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: [])

        try scratch.write(slot.source, ["Tests/__Snapshots__/ref.txt": "recorded", "Package.resolved": #"{"pins":1}"#, "Edited.swift": "by build"])
        try scratch.write(fresh, ["Edited.swift": "by agent"])

        let back = try await TreeWriteBack(git: scratch.git, fileManager: FileManager.default)
            .returnChanges(slotSource: slot.source, state: &state)
        #expect(back.returned.sorted() == ["Package.resolved", "Tests/__Snapshots__/ref.txt"])
        #expect(back.conflicts == ["Edited.swift"])
        #expect(scratch.read(fresh, "Tests/__Snapshots__/ref.txt") == "recorded")
        #expect(scratch.read(fresh, "Package.resolved") == #"{"pins":1}"#)
        #expect(scratch.read(fresh, "Edited.swift") == "by agent")

        let before = try mtime(slot.source.appending("Package.resolved"))
        let next = try await mirror.sync(top: fresh, head: head, slotSource: slot.source, state: &state, includeIgnored: [])
        #expect(next.changed == 1)
        #expect(try mtime(slot.source.appending("Package.resolved")) == before)
        #expect(scratch.read(slot.source, "Edited.swift") == "by agent")
    }
}
