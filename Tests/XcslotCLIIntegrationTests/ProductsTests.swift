import Foundation
import Testing
import XcslotTestSupport

@Suite("Where a build's products land: a build setting, a used DerivedData, a --products-to checked first")
struct ProductsTests {
    private static let fakeXcodebuild = """
    #!/bin/sh
    echo ran
    while [ $# -gt 0 ]; do
      case "$1" in
        -derivedDataPath) mkdir -p "$2/Build/Products/Debug" && echo built > "$2/Build/Products/Debug/App"; shift ;;
        -resultBundlePath) mkdir -p "$2"; shift ;;
        SYMROOT=*) d="${1#SYMROOT=}/Debug"; rm -rf "$d/App.app"; mkdir -p "$d/App.app"; echo built > "$d/App";
          echo plist > "$d/App.app/Info.plist"; [ -n "$RESOURCE" ] && echo r > "$d/App.app/Resource" ;;
      esac
      shift
    done
    [ -n "$CALLER_EDIT" ] && mkdir -p "$(dirname "$CALLER_EDIT")" && echo caller > "$CALLER_EDIT"
    true

    """

    private let harness: CLIHarness

    init() throws {
        harness = try CLIHarness()
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    @Test("products are cloned where the caller asked, replaced whole, and never over a caller's own edit or tracked source")
    func productsLand() async throws {
        let scratch = harness.scratch
        let repo = try await scratch.makeRepo(["A.swift": "a", ".gitignore": "out/\ndd/\n"])
        let worktree = try await scratch.addWorktree(repo, "task-1")
        let path = try harness.pathWithScripts(["xcodebuild": Self.fakeXcodebuild])
        let env = ["PATH": path]

        let viaSetting = await harness.run(["xcodebuild", "SYMROOT=\(worktree)/out", "build"], in: worktree, environment: env.merging(["RESOURCE": "1"]) { $1 })
        #expect(viaSetting.code == 0)
        #expect(scratch.read(worktree, "out/Debug/App") == "built\n")
        #expect(exists(worktree.appending("out/Debug/App.app/Resource")))

        try scratch.write(worktree, ["out/Debug/Notes.txt": "mine"])
        let rebuilt = await harness.run(["xcodebuild", "SYMROOT=\(worktree)/out", "build"], in: worktree, environment: env)
        #expect(rebuilt.code == 0)
        #expect(!exists(worktree.appending("out/Debug/App.app/Resource")))
        #expect(scratch.read(worktree, "out/Debug/Notes.txt") == "mine")

        #expect(await harness.run(["xcodebuild", "DSTROOT=\(worktree)/dst", "build"], in: worktree, environment: env).code == 0)

        let callerEdit = env.merging(["CALLER_EDIT": worktree.appending("shared/Debug/App")]) { $1 }
        let both = await harness.run(["xcodebuild", "SYMROOT=\(worktree)/shared", "build"], in: worktree, environment: callerEdit)
        #expect(both.code == 0)
        #expect(both.stderr.contains("left alone"))
        #expect(scratch.read(worktree, "shared/Debug/App") == "caller\n")

        let gitFile = scratch.read(worktree, ".git")
        try scratch.write(worktree, ["A.swift": "edited during the build"])
        let intoSources = await harness.run(["xcodebuild", "SYMROOT=\(worktree)", "build"], in: worktree, environment: env)
        #expect(intoSources.code == 0)
        #expect(scratch.read(worktree, ".git") == gitFile)
        #expect(scratch.read(worktree, "A.swift") == "edited during the build")

        try scratch.write(worktree, ["dd/Build/Products/Old/Stale": "from a plain xcodebuild"])
        let intoUsed = await harness.run(["xcodebuild", "-derivedDataPath", "dd", "build"], in: worktree, environment: env)
        #expect(intoUsed.code == 0)
        #expect(scratch.read(worktree, "dd/Build/Products/Debug/App") == "built\n")
        #expect(scratch.read(worktree, "dd/Build/Products/Old/Stale") == "from a plain xcodebuild")
    }

    @Test("a --products-to folder that was filled during the build, or is someone's own, is refused")
    func productsToIsChecked() async throws {
        let scratch = harness.scratch
        let repo = try await scratch.makeRepo(["A.swift": "a", ".gitignore": "out/\ndd/\n"])
        let worktree = try await scratch.addWorktree(repo, "task-1")
        let env = try ["PATH": harness.pathWithScripts(["xcodebuild": Self.fakeXcodebuild])]

        let filledDuring = await harness.run(
            ["xcodebuild", "--products-to", "fresh", "-resultBundlePath", "fresh/Result.xcresult", "build"], in: worktree, environment: env,
        )
        #expect(filledDuring.code == 101)
        #expect(exists(worktree.appending("fresh/Result.xcresult")))

        try scratch.write(worktree, ["taken/mine.txt": "keep"])
        let refused = await harness.run(["xcodebuild", "--products-to", "taken", "build"], in: worktree, environment: env)
        #expect(refused.code == 101)
        #expect(refused.stdout.isEmpty)
        #expect(scratch.read(worktree, "taken/mine.txt") == "keep")
    }

    @Test("a Tuist project is generated only for a command that touches it")
    func tuistOnlyWhenTouched() async throws {
        let scratch = harness.scratch
        let repo = try await scratch.makeRepo([
            "app/Tuist.swift": "", "app/Project.swift": "", "tools/cli/Package.swift": "",
            "bin/tuist": "#!/bin/sh\necho \"$@\" >> \"$TUIST_CALLS\"\n",
        ])
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: repo.appending("bin/tuist"))
        try await scratch.sh(repo, "git", "update-index", "--chmod=+x", "bin/tuist")
        try await scratch.gitCommit(repo, "commit", "-q", "-m", "executable")
        let calls = harness.home.appending("tuist-calls")
        let env = ["PATH": repo.appending("bin") + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? ""), "TUIST_CALLS": calls]
        func generated() -> Int {
            (scratch.read(harness.home, "tuist-calls") ?? "").split(separator: "\n").count
        }

        #expect(await harness.run(["run", "--", "true"], in: repo.appending("tools/cli"), environment: env).code == 0)
        #expect(generated() == 0)

        let named = await harness.run(["run", "--", "ls", "../../app/Project.swift"], in: repo.appending("tools/cli"), environment: env)
        #expect(named.stderr.contains("xcslot: tuist generate"))
        #expect(generated() == 1)

        #expect(await harness.run(["run", "--", "true"], in: repo.appending("app"), environment: env).stderr.contains("tuist generate"))
        #expect(await harness.run(["run", "--", "true"], in: repo, environment: env).stderr.contains("tuist generate"))
        #expect(generated() == 3)
    }
}
