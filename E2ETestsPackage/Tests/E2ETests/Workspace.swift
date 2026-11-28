import Foundation
import ProcessRunning
import Subprocess
import System

/// A scratch folder with real git repositories, removed when the value goes away.
final class Workspace: Sendable {
    let path: String

    init() throws {
        path = Self.real(NSTemporaryDirectory()) + "/xcslot-e2e-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(atPath: path)
    }

    /// The process environment without git's repository variables: a git hook exports some, and inherited they would
    /// aim the test's own `git init` and `git commit` at the repository that is running the tests.
    static func environment(adding extra: [String: String] = [:]) -> [Environment.Key: String] {
        let repositoryVariables: Set = [
            "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT",
            "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE", "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE",
            "GIT_INDEX_FILE", "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE", "GIT_PREFIX", "GIT_SHALLOW_FILE",
            "GIT_COMMON_DIR",
        ]
        var variables = ProcessInfo.processInfo.environment.filter { !repositoryVariables.contains($0.key) }
        variables.merge(extra) { _, new in new }
        return Dictionary(uniqueKeysWithValues: variables.compactMap { name, value in
            Environment.Key(rawValue: name).map { ($0, value) }
        })
    }

    @discardableResult
    func sh(_ directory: String, _ argv: String...) async throws -> String {
        let result = try await ProcessRunner().run(
            argv[0].contains("/") ? .path(FilePath(argv[0])) : .name(argv[0]), arguments: Arguments(Array(argv.dropFirst())),
            environment: .custom(Self.environment()), workingDirectory: FilePath(directory), platformOptions: PlatformOptions(),
            input: .none, output: .string(limit: 1 << 24), error: .string(limit: 1 << 20),
        )
        guard result.terminationStatus == .exited(0) else {
            throw NSError(domain: "E2E", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(argv.joined(separator: " ")): \(result.standardError)"])
        }
        return result.standardOutput
    }

    func write(_ root: String, _ files: [String: String]) throws {
        for (name, content) in files {
            let url = URL(filePath: root).appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: url)
        }
    }

    func makeRepo(_ files: [String: String], name: String) async throws -> String {
        let repo = path + "/" + name
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try await sh(repo, "git", "init", "-q", "-b", "main")
        try write(repo, files)
        try await sh(repo, "git", "add", "-A")
        try await sh(repo, "git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "base")
        return repo
    }

    func addWorktree(_ repo: String, _ name: String) async throws -> String {
        let worktree = URL(filePath: repo).deletingLastPathComponent().appending(path: name).path(percentEncoded: false)
        try await sh(repo, "git", "worktree", "add", "-q", "--detach", worktree, "HEAD")
        return worktree
    }

    private static func real(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else {
            return path
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

extension Workspace {
    /// Runs `script` with bash in `directory`; a shell is the only way to put the binary at the head of a pipe.
    func shell(_ script: String, in directory: String, environment: [String: String]) async throws -> (code: Int, out: String, err: String) {
        var variables = ["PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"]
        variables.merge(environment) { _, new in new }
        let keyed = Dictionary(uniqueKeysWithValues: variables.map { (Environment.Key(rawValue: $0.key)!, $0.value) })
        let result = try await ProcessRunner().run(
            .name("bash"), arguments: ["-c", script], environment: .custom(keyed), workingDirectory: FilePath(directory),
            platformOptions: PlatformOptions(), input: .none, output: .string(limit: 1 << 24), error: .string(limit: 1 << 24),
        )
        let code = switch result.terminationStatus {
        case let .exited(code): Int(code)
        case let .signaled(signal): 128 + Int(signal)
        }
        return (code, result.standardOutput, result.standardError)
    }
}
