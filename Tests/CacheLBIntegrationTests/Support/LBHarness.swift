@testable import CacheLBCLI
@testable import CacheLBKit
import FileManagerProtocol
import Foundation
import ProcessRunning
@testable import SlotCLI
@testable import SlotKit
import SlotTestSupport
import Synchronization
import Testing

/// What one in-process run of xc-cache-lb printed and returned.
struct LBResult {
    let code: Int32
    let stdout: String
    let stderr: String

    /// The compile lines the (fake) xcodebuild printed, one per file it had to compile.
    var compiled: [String] {
        stdout.split(separator: "\n").filter { $0.hasPrefix("SwiftCompile normal arm64 ") }.map(String.init)
    }

    /// The last stdout line parsed as JSON.
    var data: [String: Any]? {
        let line = stdout.split(separator: "\n").last.map(String.init) ?? "{}"
        return ((try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]) ?? [:])["data"] as? [String: Any]
    }

    /// The error object of the last stderr line.
    var error: [String: Any]? {
        let line = stderr.split(separator: "\n").last.map(String.init) ?? "{}"
        return ((try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]) ?? [:])["error"] as? [String: Any]
    }
}

/// A private root, real git, real clones and real child processes, with a fake `xcodebuild` first on the PATH.
final class LBHarness: Sendable {
    let scratch: Scratch
    let home: String
    let concurrency: String

    init(buildSeconds: Double = 0) throws {
        scratch = try Scratch()
        home = scratch.path.appending("home")
        concurrency = scratch.path.appending("concurrency")
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: concurrency, withIntermediateDirectories: true)
        try FakeXcodebuild.install(in: scratch.path.appending("bin"), concurrency: concurrency, seconds: buildSeconds)
    }

    /// A repository of one module with four files.
    func makeRepo() async throws -> String {
        try await scratch.makeRepo(Dictionary(uniqueKeysWithValues: (1 ... 4).map { ("Sources/Lib/F\($0).swift", "let f\($0) = \($0)\n") }))
    }

    /// Runs `xc-cache-lb <arguments>` from `directory`.
    func run(
        _ arguments: [String], in directory: String, environment extra: [String: String] = [:], space: any FreeSpaceReading = StatfsFreeSpace(),
    ) async -> LBResult {
        let stdout = Mutex(Data())
        let stderr = Mutex(Data())
        let output = CLIOutput(
            standardOutput: { chunk in stdout.withLock { $0.append(chunk) } },
            standardError: { chunk in stderr.withLock { $0.append(chunk) } },
            standardOutputIsTerminal: false,
        )
        var variables = [
            "PATH": scratch.path.appending("bin") + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"),
            "HOME": home,
            "XC_CACHE_LB_HOME": home.appending("lb"),
            "XC_CACHE_LB_MIN_FREE_GB": "0",
        ]
        variables.merge(extra) { _, new in new }
        let processes = ProcessRunner()
        let tools = SubprocessToolRunner(processes: processes, environment: variables)
        let context = CacheLBContext(
            output: output,
            dependencies: SlotDependencies(
                fileManager: FileManager.default, git: Git(tools: tools), tools: tools,
                children: SubprocessChildRunner(processes: processes), processes: SysctlProcessTable(), clock: SystemClock(),
                reporter: CacheLBProgress(output: output), output: output,
                environment: HostEnvironment(variables: variables, currentDirectory: directory, home: home, pid: ProcessInfo.processInfo.processIdentifier),
            ),
            space: space,
            cloner: ApfsCloner(fileManager: FileManager.default),
        )
        let code = await CacheLBEntryPoint.run(arguments: arguments, context: context)
        return LBResult(
            code: code,
            stdout: String(decoding: stdout.withLock { $0 }, as: UTF8.self),
            stderr: String(decoding: stderr.withLock { $0 }, as: UTF8.self),
        )
    }

    /// `xc-cache-lb xcodebuild -scheme Lib build` with extra xcodebuild arguments.
    func build(
        in directory: String, _ extra: [String] = [], environment: [String: String] = [:], space: any FreeSpaceReading = StatfsFreeSpace(),
    ) async -> LBResult {
        await run(["xcodebuild", "-scheme", "Lib"] + extra + ["build"], in: directory, environment: environment, space: space)
    }

    /// The most builds that ran at the same moment, as the fake xcodebuild counted them.
    var highestConcurrency: Int {
        let samples = (try? String(contentsOfFile: concurrency.appending("samples"), encoding: .utf8)) ?? ""
        return samples.split(separator: "\n").compactMap { Int($0) }.max() ?? 0
    }

    /// How many folders the repository's trash held each time the fake xcodebuild started, in order.
    var trashWhileBuilding: [Int] {
        let samples = (try? String(contentsOfFile: concurrency.appending("trash"), encoding: .utf8)) ?? ""
        return samples.split(separator: "\n").compactMap { Int($0) }
    }

    /// The ids of the candidates saved for the repository now.
    func candidateIDs() throws -> [String] {
        let folder = try repositoryFolder().appending("candidates")
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
    }
}

extension LBHarness {
    /// The folder of the repository's candidates and slots.
    func repositoryFolder() throws -> String {
        let root = home.appending("lb")
        // The root also holds the machine-wide `permits`; the repository's folder is the one with its record.
        let name = try #require(FileManager.default.contentsOfDirectory(atPath: root).first { FileManager.default.fileExists(atPath: root.appending($0, "repo.json")) })
        return root.appending(name)
    }

    /// The text of a file inside a saved candidate.
    func candidateFile(_ id: String, _ path: String) throws -> String? {
        try FileManager.default.contents(atPath: repositoryFolder().appending("candidates", id, path)).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Whether the repository's trash folder holds nothing.
    func trashIsEmpty() throws -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: repositoryFolder().appending("trash"))) ?? []).isEmpty
    }

    /// The last component of the worktree of the candidate a build in `directory` would start from.
    func chosenWorktree(for directory: String) async throws -> String? {
        let plan = await run(["plan", "-scheme", "Lib", "build"], in: directory)
        let options = try #require(plan.data?["options"] as? [[String: Any]])
        return (options.first { $0["chosen"] as? Bool == true }?["candidateWorktree"] as? String)?.split(separator: "/").last.map(String.init)
    }

    /// The lease operations on the repository's candidates, as a running build would use them.
    func leases(repository: String) throws -> CandidateLeases {
        let folder = try repositoryFolder()
        let layout = LBLayout(repository: Repository(worktree: repository, main: repository, directory: folder))
        let lock = DirectoryLock(fileManager: FileManager.default, processes: SysctlProcessTable(), clock: SystemClock(), pid: ProcessInfo.processInfo.processIdentifier)
        return CandidateLeases(lock: lock, layout: layout, fileManager: FileManager.default)
    }
}

extension LBHarness {
    /// Takes the repository's prune lock, as a pruner deciding what to remove does, and returns how to give it back.
    func holdPruneLock(repository: String) throws -> @Sendable () -> Void {
        let folder = try repositoryFolder()
        let lock = DirectoryLock(fileManager: FileManager.default, processes: SysctlProcessTable(), clock: SystemClock(), pid: ProcessInfo.processInfo.processIdentifier)
        let path = folder.appending("prune.lock")
        #expect(lock.tryLock(path, label: "test pruner"))
        return { lock.unlock(path) }
    }
}

extension LBHarness {
    /// Every repository folder under the root, each recognised by its `repo.json`.
    func repositoryFolders() throws -> [String] {
        let root = home.appending("lb")
        return try FileManager.default.contentsOfDirectory(atPath: root).filter {
            FileManager.default.fileExists(atPath: root.appending($0, "repo.json"))
        }.sorted().map { root.appending($0) }
    }

    /// The folder of the repository whose main checkout is named `name`.
    func folder(ofRepositoryNamed name: String) throws -> String {
        try #require(repositoryFolders().first { folder in
            FileManager.default.contents(atPath: folder.appending("repo.json")).map { String(decoding: $0, as: UTF8.self).contains("/\(name)\"") } ?? false
        })
    }

    /// Makes everything the repository folder remembers look as if it was last used long ago.
    func ageEverything(in folder: String) throws {
        var state = try object(at: folder.appending("1", "state.json"))
        state["usedAt"] = 1
        try JSONSerialization.data(withJSONObject: state).write(to: URL(filePath: folder.appending("1", "state.json")))
        for id in (try? FileManager.default.contentsOfDirectory(atPath: folder.appending("candidates"))) ?? [] where !id.hasPrefix(".") {
            let meta = folder.appending("candidates", id, "meta.json")
            var record = try object(at: meta)
            record["createdAt"] = 1
            record["lastPickedAt"] = 1
            try JSONSerialization.data(withJSONObject: record).write(to: URL(filePath: meta))
        }
    }

    private func object(at path: String) throws -> [String: Any] {
        let data = try #require(FileManager.default.contents(atPath: path))
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
