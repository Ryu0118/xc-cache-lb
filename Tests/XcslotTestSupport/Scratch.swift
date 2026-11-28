import Foundation
import ProcessRunning
import XcslotKit

/// A scratch folder with real git repositories in it, removed when the value goes away.
package final class Scratch: Sendable {
    package let path: String
    package let tools: SubprocessToolRunner
    package let git: Git

    package init() throws {
        let base = URL(filePath: RealPath.of(NSTemporaryDirectory()))
        let url = base.appending(path: "xcslot-it-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        path = url.path(percentEncoded: false)
        tools = SubprocessToolRunner(processes: ProcessRunner(), environment: ["PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": path])
        git = Git(tools: tools)
    }

    deinit {
        try? FileManager.default.removeItem(atPath: path)
    }

    /// Runs a command and fails the test setup when it fails.
    @discardableResult
    package func sh(_ directory: String, _ argv: String...) async throws -> String {
        let result = try await tools.run(argv, in: directory)
        guard result.code == 0 else {
            throw XcslotError(.internalError, "\(argv.joined(separator: " ")): \(result.standardError)")
        }
        return result.standardOutput
    }

    package func gitCommit(_ directory: String, _ arguments: String...) async throws {
        try await sh(directory, ["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false"] + arguments)
    }

    package func write(_ root: String, _ files: [String: String]) throws {
        for (name, content) in files {
            let url = URL(filePath: root).appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: url)
        }
    }

    package func read(_ root: String, _ name: String) -> String? {
        FileManager.default.contents(atPath: root.appending(name)).map { String(decoding: $0, as: UTF8.self) }
    }

    /// A committed repository with the given files.
    package func makeRepo(_ files: [String: String], name: String = "app") async throws -> String {
        let repo = path.appending(name)
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try await sh(repo, "git", "init", "-q", "-b", "main")
        try write(repo, files)
        try await sh(repo, "git", "add", "-A")
        try await gitCommit(repo, "commit", "-q", "-m", "base")
        return repo
    }

    package func addWorktree(_ repo: String, _ name: String) async throws -> String {
        let worktree = repo.parentPath.appending(name)
        try await sh(repo, "git", "worktree", "add", "-q", "--detach", worktree, "HEAD")
        return worktree
    }

    package func head(_ worktree: String) async throws -> String {
        try await sh(worktree, "git", "rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A slot's checkout: a detached git worktree of `repo` under its own folder.
    package func makeSlot(_ repo: String) async throws -> SlotPaths {
        let slot = SlotPaths(repositoryDirectory: path.appending("slots", "repo"), number: 1)
        try FileManager.default.createDirectory(atPath: slot.directory, withIntermediateDirectories: true)
        try await sh(repo, "git", "worktree", "add", "-q", "--detach", slot.source, "HEAD")
        return slot
    }

    private func sh(_ directory: String, _ argv: [String]) async throws {
        let result = try await tools.run(argv, in: directory)
        guard result.code == 0 else {
            throw XcslotError(.internalError, "\(argv.joined(separator: " ")): \(result.standardError)")
        }
    }
}
