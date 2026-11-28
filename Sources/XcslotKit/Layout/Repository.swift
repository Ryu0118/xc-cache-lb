import CryptoKit
import Foundation

/// A repository as xcslot sees it: the worktree the command ran from and where the repository's slots live.
package struct Repository: Equatable, Sendable {
    /// The worktree the command was run from.
    package let worktree: String
    /// The repository's main checkout, shared by all its worktrees.
    package let main: String
    /// This repository's folder under the slots root.
    package let directory: String

    package init(worktree: String, main: String, directory: String) {
        self.worktree = worktree
        self.main = main
        self.directory = directory
    }

    /// The folder name alone is not unique, so two repositories called `app` get different folders.
    package static func directory(root: String, main: String) -> String {
        let digest = SHA256.hash(data: Data(main.utf8)).map { String(format: "%02x", $0) }.joined()
        return root.appending("\(main.lastComponent)-\(digest.prefix(8))")
    }

    /// Where the repository's main checkout is recorded, so housekeeping can tell when the repository is gone.
    package var recordPath: String {
        directory.appending("repo.json")
    }

    /// Where each run's full log is kept.
    package var logsDirectory: String {
        directory.appending("logs")
    }
}
