import Foundation

/// Finds which repository a directory belongs to, through git.
package struct RepositoryResolver: Sendable {
    private let git: any GitRunning

    /// Creates a resolver that asks `git`.
    package init(git: some GitRunning) {
        self.git = git
    }

    /// The repository `directory` is inside; `slotsRoot` decides where its slots live.
    package func resolve(from directory: String, slotsRoot: String) async throws -> Repository {
        let top: String
        do {
            top = try await git.output(["rev-parse", "--show-toplevel"], in: directory)
        } catch let error as XcslotError where error.code == .toolMissing {
            throw error
        } catch {
            throw XcslotError(
                .notARepository,
                "\(directory) is not inside a git worktree",
                hint: "Run xcslot from the project's checkout, or pass --from <dir>",
            )
        }
        let worktree = top.trimmingCharacters(in: .whitespacesAndNewlines)
        let common = try await git.output(
            ["rev-parse", "--path-format=absolute", "--git-common-dir"],
            in: worktree,
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        // A bare repository or a separate git dir has no main checkout; the git dir itself names the repository.
        let main = common.lastComponent == ".git" ? common.parentPath : common
        return Repository(
            worktree: worktree,
            main: main,
            directory: Repository.directory(root: slotsRoot, main: main),
        )
    }

    /// The commit the worktree is on; a repository without a commit cannot be mirrored.
    package func head(of worktree: String) async throws -> String {
        do {
            let out = try await git.output(["rev-parse", "--verify", "-q", "HEAD^{commit}"], in: worktree)
            return out.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch let error as XcslotError where error.code == .toolMissing {
            throw error
        } catch {
            throw XcslotError(
                .usageError,
                "\(worktree) has no commit yet",
                hint: "Commit once; a slot is a checkout of a commit plus your changes",
            )
        }
    }
}
