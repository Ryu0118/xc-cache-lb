import FileManagerProtocol
import Foundation

/// The prepare steps a slot needs before a command: Tuist's when the command touches the Tuist project, then the
/// project's own.
package struct PrepareStepPlanner: Sendable {
    private static let tuistManifest = try? NSRegularExpression(
        pattern: #"(^|/)(Project|Tuist|Workspace|Package)\.swift$|/Tuist/.*\.swift$|Package\.resolved$"#,
    )
    private static let tuistPackages = try? NSRegularExpression(pattern: #"(^|/)Tuist/Package\.(swift|resolved)$"#)
    private static let miseFiles = ["mise.toml", ".mise.toml", ".tool-versions"]

    private let git: any GitRunning
    private let fileManager: any FileManagerProtocol

    /// Creates a planner that lists the slot's files through `git`.
    package init(git: some GitRunning, fileManager: some FileManagerProtocol) {
        self.git = git
        self.fileManager = fileManager
    }

    /// The steps for `config` in the slot at `slotSource`. `touched` holds the repository-relative directory the
    /// command runs in and the paths it names; "." is the repository root.
    package func steps(slotSource: String, config: ProjectConfig, touched: [String]) async throws -> [PrepareStep] {
        let tracked = try await git.list(["ls-files", "-co", "--exclude-standard"], in: slotSource)
        var steps = tuistSteps(slotSource: slotSource, tracked: tracked, touched: touched)
        for step in config.prepare {
            let inputs = try await git.list(["ls-files", "-co", "--exclude-standard", "--"] + step.inputs, in: slotSource)
            steps.append(PrepareStep(
                name: step.name,
                argv: step.run,
                directory: slotSource,
                inputs: inputs.map { slotSource.appending($0) },
                outputs: step.outputs,
            ))
        }
        return steps
    }

    /// A Tuist project is generated inside the slot: the generated workspace holds absolute paths, and `tuist
    /// install` checkouts do too, so neither can be mirrored from the worktree.
    private func tuistSteps(slotSource: String, tracked: [String], touched: [String]) -> [PrepareStep] {
        let manifests = tracked.filter { $0 == "Tuist.swift" || $0.hasSuffix("/Tuist.swift") }
        guard let manifest = manifests.min(by: { depth($0) < depth($1) }) else {
            return []
        }
        let relative = manifest.parentPath
        // A command run elsewhere in the repository, such as `swift build` in a standalone package, needs no project.
        guard touched.contains(where: { within($0, relative) || within(relative, $0) }) else {
            return []
        }
        let projectDirectory = relative == "." ? slotSource : slotSource.appending(relative)
        let inProject = tracked.filter { relative == "." || $0.hasPrefix(relative + "/") }
        let tuist = tuistCommand(slotSource: slotSource, projectDirectory: projectDirectory)
        var steps: [PrepareStep] = []
        let packages = inProject.filter { matches(Self.tuistPackages, $0) }
        if !packages.isEmpty {
            steps.append(PrepareStep(
                name: "tuist install",
                argv: tuist + ["install"],
                directory: projectDirectory,
                inputs: packages.map { slotSource.appending($0) },
                outputs: [],
                requires: [projectDirectory.appending("Tuist", ".build")],
            ))
        }
        steps.append(PrepareStep(
            name: "tuist generate",
            argv: tuist + ["generate", "--no-open"],
            directory: projectDirectory,
            inputs: inProject.filter { matches(Self.tuistManifest, $0) }.map { slotSource.appending($0) },
            // Manifests glob sources, so a file added or removed changes the project without touching a manifest.
            salt: inProject.joined(separator: "\0"),
            outputs: ["*.xcodeproj", "*.xcworkspace", "Derived"],
        ))
        return steps
    }

    /// A repository that pins Tuist with mise is run through mise, so the slot builds with the pinned version.
    private func tuistCommand(slotSource: String, projectDirectory: String) -> [String] {
        let pinned = [slotSource, projectDirectory].contains { directory in
            Self.miseFiles.contains { name in
                guard let data = fileManager.contents(atPath: directory.appending(name)) else {
                    return false
                }
                return String(decoding: data, as: UTF8.self).range(of: #"\btuist\b"#, options: .regularExpression) != nil
            }
        }
        return pinned ? ["mise", "exec", "--", "tuist"] : ["tuist"]
    }

    private func depth(_ path: String) -> Int {
        path.split(separator: "/").count
    }

    /// Whether `path` is `directory` or lies under it; both are relative to the repository root, which is ".".
    private func within(_ path: String, _ directory: String) -> Bool {
        directory == "." || path == directory || path.hasPrefix(directory + "/")
    }

    private func matches(_ expression: NSRegularExpression?, _ text: String) -> Bool {
        guard let expression else {
            return false
        }
        return expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
