import FileManagerProtocol
import Foundation

/// Locates, reads and decodes the config documents. Defaulting and validation are `UserConfig.read` / `ProjectConfig.read`.
package struct ConfigLoader: Sendable {
    /// The file name of a repository's own settings.
    package static let projectFileName = ".xcslot.json"

    private let fileManager: any FileManagerProtocol

    /// Creates a loader that reads through `fileManager`.
    package init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
    }

    /// The user config at `path`; a missing file means defaults.
    package func loadUser(at path: String) throws -> UserConfig {
        let (config, problems) = try UserConfig.read(document(at: path))
        try check(problems, path: path)
        return config
    }

    /// The xc-cache-lb user config at `path`; a missing file means defaults.
    package func loadCacheLBUser(at path: String) throws -> CacheLBUserConfig {
        let (config, problems) = try CacheLBUserConfig.read(document(at: path))
        try check(problems, path: path)
        return config
    }

    /// The project config of the repository checked out at `worktree`; a missing file means defaults.
    package func loadProject(worktree: String) throws -> ProjectConfig {
        let path = worktree.appending(Self.projectFileName)
        let (config, problems) = try ProjectConfig.read(document(at: path))
        try check(problems, path: path)
        return config
    }

    private func document(at path: String) throws -> JSONValue {
        guard fileManager.fileExists(atPath: path), let data = fileManager.contents(atPath: path) else {
            return .object([:])
        }
        do {
            return try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            throw invalid(path, problem: "the file is not valid JSON")
        }
    }

    private func check(_ problems: [String], path: String) throws {
        if !problems.isEmpty {
            throw invalid(path, problem: problems.joined(separator: "; "))
        }
    }

    private func invalid(_ path: String, problem: String) -> XcslotError {
        XcslotError(
            .stateInvalid,
            "\(path) is not a valid xcslot config",
            hint: problem,
            details: ["path": .string(path)],
            next: [NextCommand.read(.doctor, why: "it lists every problem with the config and the slots")],
        )
    }
}
