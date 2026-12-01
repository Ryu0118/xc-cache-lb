import FileManagerProtocol
import Foundation

/// Reads and writes `state.json` and `repo.json`.
package struct SlotStateStore: Sendable {
    private let fileManager: any FileManagerProtocol

    /// Creates a store over `fileManager`.
    package init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
    }

    /// The state at `path`; an unreadable one is an empty state, because a sync rebuilds all of it.
    package func read(at path: String) -> SlotState {
        guard let data = fileManager.contents(atPath: path),
              let state = try? JSONDecoder().decode(SlotState.self, from: data)
        else {
            return SlotState()
        }
        return state
    }

    /// Writes the state through a temporary file so a reader never sees half of it.
    package func write(_ state: SlotState, at path: String) throws {
        try fileManager.createDirectory(atPath: path.parentPath, withIntermediateDirectories: true)
        let temporary = "\(path).tmp"
        let data = try JSONEncoder().encode(state)
        guard fileManager.createFile(atPath: temporary, contents: data) else {
            throw XcslotError(.syncFailed, "Could not write \(path)")
        }
        if fileManager.fileExists(atPath: path) {
            try fileManager.removeItem(atPath: path)
        }
        try fileManager.moveItem(atPath: temporary, toPath: path)
    }

    /// The main checkout recorded for a repository folder, or nil when it was never recorded.
    package func mainCheckout(of repositoryDirectory: String) -> String? {
        guard let data = fileManager.contents(atPath: repositoryDirectory.appending("repo.json")),
              let record = try? JSONDecoder().decode(RepositoryRecord.self, from: data)
        else {
            return nil
        }
        return record.main
    }

    /// Records a repository's main checkout so housekeeping can tell when the repository is gone.
    package func recordMainCheckout(_ main: String, in repositoryDirectory: String) throws {
        let data = try JSONEncoder().encode(RepositoryRecord(main: main))
        guard fileManager.createFile(atPath: repositoryDirectory.appending("repo.json"), contents: data) else {
            throw XcslotError(.syncFailed, "Could not record the repository in \(repositoryDirectory)")
        }
    }
}

private struct RepositoryRecord: Codable {
    let main: String
}
