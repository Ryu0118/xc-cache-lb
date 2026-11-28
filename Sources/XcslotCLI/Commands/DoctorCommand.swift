import ArgumentParser
import XcslotKit

/// Checks the tools, the config and the slots root.
struct DoctorCommand: ContextualCommand {
    static let meta = CommandMeta(examples: ["xcslot doctor", "xcslot doctor --json"], errors: [])

    static let configuration = CommandConfiguration(
        commandName: "doctor",
        abstract: "Check the tools, the config and the slots root; each failed check says how to fix it",
        discussion: meta.helpText,
    )

    /// Prints every check and how to fix the ones that failed.
    func run(context: CLIContext, presenter: OutputPresenter) async throws -> Int32 {
        let checks = await DoctorRunner(dependencies: context.dependencies).run()
        let failed = checks.filter { !$0.ok }.count
        let summary = failed == 0 ? "Everything xcslot needs is in place" : "\(failed) of \(checks.count) checks failed"
        try presenter.success(CommandOutput(data: DoctorReport(checks: checks), summary: summary)) { output in
            let lines = output.data.checks.map { check in
                "\(check.ok ? "ok  " : "FAIL") \(check.name): \(check.detail)\(check.fix.map { "\n     fix: \($0)" } ?? "")"
            }
            return (lines + [output.summary ?? ""]).joined(separator: "\n")
        }
        return 0
    }
}

/// The data `xcslot doctor` prints.
struct DoctorReport: Encodable, Sendable {
    let checks: [DoctorCheck]
}
