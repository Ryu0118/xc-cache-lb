import CacheLBKit

/// The text form of a plan.
enum PlanRendering {
    /// One line per option, the one a build started now would take marked.
    static func render(_ report: PlanReport) -> String {
        let header = ["\(report.build) · \(report.actions.joined(separator: "+")) · \(report.worktree)"]
        let lines = report.options.map { option in
            let mark = option.chosen ? "→" : " "
            let source = option.candidate.map { "candidate \($0) (from \(option.candidateWorktree ?? "?"))" } ?? "cold start"
            let state = option.busy ? " [busy]" : ""
            return "\(mark) slot \(option.slot)\(state): \(source): about \(Int(option.estimatedFiles)) of \(Int(option.totalFiles)) files to compile, \(option.changedFiles) differ"
        }
        return (header + lines).joined(separator: "\n")
    }
}
