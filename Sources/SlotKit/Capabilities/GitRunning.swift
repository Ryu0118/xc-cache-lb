/// The git questions xcslot asks. Every call runs with git's repository variables removed from the environment.
package protocol GitRunning: Sendable {
    /// Runs `git <arguments>` in `directory` and returns stdout; a non-zero exit throws `sync_failed`.
    func output(_ arguments: [String], in directory: String) async throws -> String
}

package extension GitRunning {
    /// Runs a git command that lists NUL-separated entries (`-z`) and returns them.
    func list(_ arguments: [String], in directory: String) async throws -> [String] {
        guard let subcommand = arguments.first else {
            return []
        }
        let out = try await output([subcommand, "-z"] + arguments.dropFirst(), in: directory)
        return out.split(separator: "\0").map(String.init)
    }
}
