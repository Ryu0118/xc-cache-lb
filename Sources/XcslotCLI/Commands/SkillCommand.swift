import ArgumentParser
import XcslotKit

/// The agent skill that teaches a coding agent to build through xcslot.
struct SkillCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "skill",
        abstract: "The agent skill that teaches a coding agent to build through xcslot",
        subcommands: [SkillPrintCommand.self, SkillInstallCommand.self],
        defaultSubcommand: SkillPrintCommand.self,
    )
}

/// Prints the skill.
struct SkillPrintCommand: ContextualCommand {
    static let meta = CommandMeta(examples: ["xcslot skill"], errors: [])

    static let configuration = CommandConfiguration(
        commandName: "print",
        abstract: "Print the skill",
        discussion: meta.helpText,
    )

    /// Writes the skill text to stdout.
    func run(context: CLIContext, presenter _: OutputPresenter) async throws -> Int32 {
        context.output.print(AgentSkill.text)
        return 0
    }
}

/// Writes the skill into an agent's skills folder.
struct SkillInstallCommand: ContextualCommand {
    static let meta = CommandMeta(examples: ["xcslot skill install --dir ~/.claude/skills"], errors: [])

    static let configuration = CommandConfiguration(
        commandName: "install",
        abstract: "Write the skill into an agent's skills folder as xcslot/SKILL.md",
        discussion: meta.helpText,
    )

    @Option(name: .customLong("dir"), help: ArgumentHelp("The skills folder, for example ~/.claude/skills.", valueName: "dir"))
    var directory: String

    /// Installs the skill and prints where it went.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let installer = SkillInstallRunner(fileManager: context.dependencies.fileManager, environment: context.dependencies.environment)
        let path = try installer.run(skill: AgentSkill.text, directory: directory)
        try presenter.success(CommandOutput(data: InstalledSkill(path: path), summary: "Installed the skill at \(path)"))
        return 0
    }
}

/// The data `xcslot skill install` prints.
struct InstalledSkill: Encodable, Sendable {
    let path: String
}
