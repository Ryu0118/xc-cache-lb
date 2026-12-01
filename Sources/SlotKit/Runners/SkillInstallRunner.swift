import FileManagerProtocol
import Foundation

/// Writes the agent skill into a skills folder as `xcslot/SKILL.md`.
package struct SkillInstallRunner: Sendable {
    private let fileManager: any FileManagerProtocol
    private let environment: HostEnvironment

    /// Creates the runner; `environment` supplies the home and current directories that `--dir` resolves against.
    package init(fileManager: some FileManagerProtocol, environment: HostEnvironment) {
        self.fileManager = fileManager
        self.environment = environment
    }

    /// Installs `skill` under `directory` (a leading `~` means the home directory) and returns the file written.
    package func run(skill: String, directory: String) throws -> String {
        let expanded = directory == "~" || directory.hasPrefix("~/") ? environment.home + directory.dropFirst() : directory
        let target = PathMath.resolve(expanded, against: environment.currentDirectory).appending("xcslot")
        try fileManager.createDirectory(atPath: target, withIntermediateDirectories: true)
        let file = target.appending("SKILL.md")
        guard fileManager.createFile(atPath: file, contents: Data(skill.utf8)) else {
            throw XcslotError(.syncFailed, "Could not write \(file)")
        }
        return file
    }
}
