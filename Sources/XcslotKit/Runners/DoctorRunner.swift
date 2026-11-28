import FileManagerProtocol
import Foundation

/// Checks the tools, the config and the slots root; each failed check says how to fix it.
package struct DoctorRunner: Sendable {
    private let dependencies: SlotDependencies

    /// Creates the runner over the outside world.
    package init(dependencies: SlotDependencies) {
        self.dependencies = dependencies
    }

    /// Runs every check and returns them in order.
    package func run() async -> [DoctorCheck] {
        var checks = [
            await tool("git", ["git", "--version"], fix: "Install the Xcode command line tools: xcode-select --install"),
            await tool("xcodebuild", ["xcodebuild", "-version"], fix: "Install Xcode and select it: sudo xcode-select -s /Applications/Xcode.app"),
            await tool("dsymutil", ["xcrun", "--find", "dsymutil"], fix: "Install Xcode; without it handed-out products carry no debug symbols"),
        ]
        let environment = dependencies.environment
        let loaded = loadConfig()
        checks.append(loaded.check)
        let root = environment.slotsRoot(configured: loaded.config?.root)
        checks.append(await cloneCheck(root))
        checks += await projectChecks(root: root)
        return checks
    }

    private func loadConfig() -> (config: UserConfig?, check: DoctorCheck) {
        let path = dependencies.environment.configPath
        do {
            let config = try ConfigLoader(fileManager: dependencies.fileManager).loadUser(at: path)
            let source = dependencies.fileManager.fileExists(atPath: path) ? path : "defaults"
            return (config, DoctorCheck(
                name: "config", ok: true,
                detail: "\(source): \(config.slots) slots per repository, \(config.maxConcurrent) commands at once"
            ))
        } catch let error as XcslotError {
            return (nil, DoctorCheck(name: "config", ok: false, detail: error.message, fix: error.hint ?? "Fix \(path)"))
        } catch {
            return (nil, DoctorCheck(name: "config", ok: false, detail: error.localizedDescription, fix: "Fix \(path)"))
        }
    }

    private func projectChecks(root: String) async -> [DoctorCheck] {
        let environment = dependencies.environment
        guard let repository = try? await RepositoryResolver(git: dependencies.git)
            .resolve(from: environment.currentDirectory, slotsRoot: root)
        else {
            return []
        }
        var checks: [DoctorCheck] = []
        do {
            let project = try ConfigLoader(fileManager: dependencies.fileManager).loadProject(worktree: repository.worktree)
            let ignored = project.includeIgnored.isEmpty ? "none" : project.includeIgnored.joined(separator: " ")
            checks.append(DoctorCheck(
                name: "project", ok: true,
                detail: "\(repository.worktree): \(project.prepare.count) prepare steps, ignored inputs \(ignored)"
            ))
        } catch let error as XcslotError {
            checks.append(DoctorCheck(name: "project", ok: false, detail: error.message, fix: error.hint ?? "Fix .xcslot.json"))
        } catch {
            checks.append(DoctorCheck(name: "project", ok: false, detail: error.localizedDescription, fix: "Fix .xcslot.json"))
        }
        let tuist = (try? await dependencies.git.list(["ls-files", "--", "Tuist.swift", "*/Tuist.swift"], in: repository.worktree)) ?? []
        if !tuist.isEmpty {
            checks.append(await tool(
                "tuist", ["sh", "-c", "mise exec -- tuist version 2>/dev/null || tuist version"], fix: "Install Tuist, or pin it with mise"
            ))
        }
        return checks
    }

    private func tool(_ name: String, _ argv: [String], fix: String) async -> DoctorCheck {
        do {
            let result = try await dependencies.tools.run(argv, in: nil)
            if result.code == 0 {
                return DoctorCheck(name: name, ok: true, detail: Self.firstLine(result.standardOutput.isEmpty ? result.standardError : result.standardOutput))
            }
            return DoctorCheck(name: name, ok: false, detail: Self.firstLine(result.standardError.isEmpty ? result.standardOutput : result.standardError), fix: fix)
        } catch {
            let message = (error as? XcslotError)?.message ?? error.localizedDescription
            return DoctorCheck(name: name, ok: false, detail: message, fix: fix)
        }
    }

    /// Slots cost no disk and no time to hand out only when the volume can clone files.
    private func cloneCheck(_ root: String) async -> DoctorCheck {
        let fileManager = dependencies.fileManager
        let probe = root.appending(".clone-probe-\(dependencies.environment.pid)")
        defer {
            try? fileManager.removeItem(atPath: probe)
            try? fileManager.removeItem(atPath: probe + ".clone")
        }
        do {
            try fileManager.createDirectory(atPath: root, withIntermediateDirectories: true)
            _ = fileManager.createFile(atPath: probe, contents: Data("probe".utf8))
            let cloned = try await dependencies.tools.run(["cp", "-c", probe, probe + ".clone"], in: nil)
            let works = cloned.code == 0
            return DoctorCheck(
                name: "clone", ok: works,
                detail: works ? "\(root) supports APFS clones" : "\(root) cannot clone files",
                fix: works ? nil : "Put the slots root on an APFS volume (set `root` in the config)"
            )
        } catch {
            return DoctorCheck(name: "clone", ok: false, detail: String(describing: error), fix: "Make \(root) writable")
        }
    }

    private static func firstLine(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? ""
    }
}
