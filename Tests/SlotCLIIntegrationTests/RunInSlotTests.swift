import Foundation
import SlotTestSupport
import Testing

@Suite("Running a command in a warm slot, from the command line down to real git and real processes")
struct RunInSlotTests {
    private let harness: CLIHarness

    init() throws {
        harness = try CLIHarness()
    }

    private var scratch: Scratch {
        harness.scratch
    }

    @Test("a command line that does not parse is a usage error whose next command runs as printed")
    func usageErrorNextRuns() async throws {
        let failed = await harness.run(["slots", "bogus"], in: harness.home)
        #expect(failed.code == 101)
        #expect(failed.stdout.isEmpty)
        let next = try #require(((failed.error?["next"] as? [[String: Any]])?.first?["command"]) as? String)
        #expect(next.hasPrefix("xcslot "))
        let followed = await harness.run(next.split(separator: " ").dropFirst().map(String.init), in: harness.home)
        #expect(followed.code == 0)
        #expect(followed.json["ok"] as? Bool == true)
    }

    @Test("a --json after the wrapped command's first word reaches that command, and one before it is xcslot's")
    func jsonBelongsToTheWrappedCommand() async throws {
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        let worktree = try await scratch.addWorktree(repo, "task-1")
        let passed = await harness.run(["run", "sh", "-c", #"echo "$@""#, "_", "--json"], in: worktree)
        #expect(passed.stdout == "--json\n")
        #expect(passed.code == 0)

        let asked = await harness.run(["--json", "run", "sh", "-c", #"echo "$@""#, "_", "--json"], in: worktree)
        #expect(asked.stdout == "--json\n")
        let status = await harness.run(["status", "--json"], in: worktree)
        #expect(status.json["ok"] as? Bool == true)
    }

    @Test("running with no command prints the help and reports a usage error")
    func noCommand() async {
        let result = await harness.run([], in: harness.home)
        #expect(result.code == 101)
        #expect(result.stdout.contains("USAGE"))
    }

    @Test("outside a repository a build command fails with not_a_repository")
    func notARepository() async {
        let result = await harness.run(["run", "--", "true"], in: harness.home)
        #expect(result.code == 102)
        #expect(result.error?["code"] as? String == "not_a_repository")
    }

    @Test("a command runs in the slot's copy of the caller's directory and its exit code comes back")
    func runsInSlot() async throws {
        let repo = try await scratch.makeRepo(["ios/App.swift": "let a = 1\n", "README.md": "x"])
        let worktree = try await scratch.addWorktree(repo, "task-1")
        let script = #"echo "$PWD/App.swift:1:5: error: made up"; echo made > Generated.txt; exit 7"#

        let built = await harness.run(["run", "--", "sh", "-c", script], in: worktree.appending("ios"))
        #expect(built.code == 7)
        #expect(built.stdout == "\(worktree)/ios/App.swift:1:5: error: made up\n")
        #expect(scratch.read(worktree, "ios/Generated.txt") == "made\n")
        #expect(built.stderr.contains("returned 1 files the command wrote: ios/Generated.txt"))
        #expect(built.stderr.range(of: #"xcslot: slot 1: sh exited 7 after [\d.]+s; log: "#, options: .regularExpression) != nil)

        let listed = await harness.run(["slots", "list"], in: worktree)
        #expect(listed.data?["repository"] as? String == repo)
        let slots = try #require(listed.data?["slots"] as? [[String: Any]])
        #expect(slots.first?["n"] as? Int == 1)
        #expect(slots.first?["busy"] as? Bool == false)
        #expect(slots.first?["warmFor"] as? String == worktree)

        let slotRoot = harness.home.appending("slots")
        let repositoryFolder = try #require(try FileManager.default.contentsOfDirectory(atPath: slotRoot).first { $0.hasPrefix("app-") })
        #expect(try FileManager.default.contentsOfDirectory(atPath: slotRoot.appending(repositoryFolder, "logs")).count == 1)
    }

    @Test("a second worktree reuses the slot, and a command inside a slot takes no second one")
    func reusesSlot() async throws {
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        let first = try await scratch.addWorktree(repo, "one")
        let second = try await scratch.addWorktree(repo, "two")
        try scratch.write(second, ["A.swift": "a edited"])

        let warm = await harness.run(["run", "--", "true"], in: first)
        #expect(warm.stderr.contains("slot 1: synced 0 changed files"))
        let reused = await harness.run(["run", "--", "cat", "A.swift"], in: second)
        #expect(reused.stdout == "a edited")
        #expect(reused.stderr.contains("slot 1: synced 1 changed files"))

        let nested = await harness.run(
            ["run", "--", "sh", "-c", "echo $XCSLOT_DERIVED_DATA"], in: second, environment: ["XCSLOT_DERIVED_DATA": "/outer/DerivedData"],
        )
        #expect(nested.stdout == "/outer/DerivedData\n")
        #expect(nested.stderr.isEmpty)
    }

    @Test("xcodebuild sees the same environment from every worktree and agent session, so Xcode keeps its build plan")
    func sameEnvironment() async throws {
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        let second = try await scratch.addWorktree(repo, "two")
        let path = try harness.pathWithScripts(["xcodebuild": "#!/bin/sh\nenv | sort > \"$HOME/env.txt\"\n"])
        func session(_ id: String, _ directory: String) -> [String: String] {
            [
                "PATH": path, "PWD": directory, "OLDPWD": "/elsewhere/\(id)", "SHLVL": id, "TERM_SESSION_ID": id,
                "CLAUDE_CODE_SESSION_ID": id, "CODEX_THREAD_ID": id, "HERDR_PANE_ID": id, "GHOSTTY_SURFACE_ID": id,
                "ZENO_PID": id, "__MISE_SESSION": id, "KEEP_ME": "1",
            ]
        }
        func seen(_ directory: String, _ id: String) async -> String {
            let result = await harness.run(["xcodebuild", "build"], in: directory, environment: session(id, directory))
            #expect(result.code == 0)
            return scratch.read(harness.home, "env.txt") ?? ""
        }
        let first = await seen(repo, "1")
        #expect(await seen(second, "2") == first)
        #expect(first.contains("KEEP_ME=1\n"))
        #expect(first.range(of: #"(?m)^PWD=.*/1/src$"#, options: .regularExpression) != nil)
        #expect(first.range(of: #"(?m)^(OLDPWD|TERM_SESSION_ID|CLAUDE_|CODEX_|HERDR_|GHOSTTY_|ZENO_|__MISE_|XCSLOT_WORKTREE)"#, options: .regularExpression) == nil)

        let run = await harness.run(["run", "--", "sh", "-c", "echo $XCSLOT_WORKTREE"], in: second)
        #expect(run.stdout == "\(second)\n")
    }

    @Test("git variables exported by a hook point neither xcslot nor the wrapped command at another repository")
    func gitHookVariables() async throws {
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        let bystander = try await scratch.makeRepo(["B.swift": "b"], name: "bystander")
        let worktree = try await scratch.addWorktree(repo, "task-1")
        let hookEnv = ["GIT_DIR": bystander.appending(".git"), "GIT_INDEX_FILE": bystander.appending(".git/index")]
        let before = try await scratch.head(bystander)

        let built = await harness.run(["run", "--", "git", "rev-parse", "HEAD"], in: worktree, environment: hookEnv)
        #expect(built.code == 0)
        #expect(try await built.stdout == "\(scratch.head(worktree))\n")
        #expect(try await scratch.head(bystander) == before)
        #expect(try await scratch.sh(bystander, "git", "status", "--porcelain").isEmpty)
    }

    @Test("a submodule's files are mirrored, and a slots folder deleted by hand is set up again")
    func submodule() async throws {
        let sub = try await scratch.makeRepo(["S.swift": "from the submodule"], name: "sub")
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        try await scratch.gitCommit(repo, "-c", "protocol.file.allow=always", "submodule", "add", "-q", sub, "Vendor/sub")
        try await scratch.gitCommit(repo, "commit", "-q", "-m", "submodule")
        let worktree = try await scratch.addWorktree(repo, "task-1")
        try await scratch.gitCommit(worktree, "-c", "protocol.file.allow=always", "submodule", "update", "-q", "--init")
        try scratch.write(worktree, ["Vendor/sub/New.swift": " and a new file"])

        let built = await harness.run(["run", "--", "cat", "Vendor/sub/S.swift", "Vendor/sub/New.swift"], in: worktree)
        #expect(built.stdout == "from the submodule and a new file")
        #expect(built.code == 0)

        try FileManager.default.removeItem(atPath: harness.home.appending("slots"))
        let again = await harness.run(["run", "--", "cat", "A.swift"], in: worktree)
        #expect(again.stdout == "a")
        #expect(again.code == 0)
    }

    @Test("a repository checked out at a gitlink that .gitmodules does not name is mirrored, uncommitted files included")
    func gitlinkWithoutGitmodules() async throws {
        let vendored = try await scratch.makeRepo(["V.swift": "vendored"], name: "vendored")
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        try await scratch.sh(repo, "git", "clone", "-q", vendored, "Vendor/lib")
        try await scratch.gitCommit(repo, "add", "Vendor/lib")
        try await scratch.gitCommit(repo, "commit", "-q", "-m", "gitlink")
        try scratch.write(repo, ["Vendor/lib/New.swift": " and a new file"])

        let built = await harness.run(["run", "--", "cat", "Vendor/lib/V.swift", "Vendor/lib/New.swift"], in: repo)
        #expect(built.stdout == "vendored and a new file")
        #expect(built.code == 0)
    }

    @Test("a bare repository's worktree builds, --from may be a symlink, and a repository needs a first commit")
    func bareAndSymlinkAndUnborn() async throws {
        let repo = try await scratch.makeRepo(["ios/App.swift": "app"])
        let bare = scratch.path.appending("proj.git")
        try await scratch.sh(repo, "git", "clone", "-q", "--bare", repo, bare)
        let worktree = scratch.path.appending("wt")
        try await scratch.sh(bare, "git", "worktree", "add", "-q", worktree, "main")

        let built = await harness.run(["run", "--", "cat", "ios/App.swift"], in: worktree)
        #expect(built.stdout == "app")
        #expect(built.code == 0)

        let link = scratch.path.appending("link")
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: worktree)
        let viaLink = await harness.run(["run", "--from", link.appending("ios"), "--", "pwd"], in: harness.home)
        #expect(viaLink.stdout == "\(worktree)/ios\n")

        let empty = scratch.path.appending("empty")
        try FileManager.default.createDirectory(atPath: empty, withIntermediateDirectories: true)
        try await scratch.sh(empty, "git", "init", "-q")
        let unborn = await harness.run(["run", "--", "true"], in: empty)
        #expect(unborn.code == 101)
        #expect((unborn.error?["message"] as? String)?.contains("has no commit yet") == true)
    }

    @Test("a folder sync cannot read fails as sync_failed, not as an internal error")
    func unreadableFolder() async throws {
        let repo = try await scratch.makeRepo(["Locked/A.swift": "a"])
        let worktree = try await scratch.addWorktree(repo, "task-1")
        let locked = worktree.appending("Locked")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }
        let built = await harness.run(["run", "--", "true"], in: worktree)
        #expect(built.error?["code"] as? String == "sync_failed")
    }

    @Test("removing slots needs --yes and reports what it removed")
    func removeNeedsYes() async throws {
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        _ = await harness.run(["run", "--", "true"], in: repo)

        let refused = await harness.run(["slots", "remove", "--all"], in: repo)
        #expect(refused.code == 112)
        #expect(refused.error?["code"] as? String == "confirmation_required")
        #expect(await harness.run(["slots", "remove", "9", "--yes"], in: repo).code == 111)

        let removed = await harness.run(["slots", "remove", "1", "--yes"], in: repo)
        #expect(removed.data?["removed"] as? [Int] == [1])
        #expect(removed.data?["busy"] as? [Int] == [])
        let remaining = await harness.run(["slots", "list"], in: repo)
        #expect((remaining.data?["slots"] as? [Any])?.isEmpty == true)
    }

    @Test("an invalid config is reported with the file and the problem")
    func invalidConfig() async throws {
        let repo = try await scratch.makeRepo(["A.swift": "a"])
        try scratch.write(harness.home, ["config.json": #"{"slots":0,"colour":"red"}"#])
        let result = await harness.run(["run", "--", "true"], in: repo)
        #expect(result.code == 115)
        #expect((result.error?["details"] as? [String: String])?["path"] == harness.home.appending("config.json"))
    }
}
