import CacheLBKit

/// The text form of the status.
enum StatusRendering {
    /// Slots first, then candidates newest first.
    static func render(_ report: CacheStatusReport) -> String {
        var lines = ["\(report.repository)  (\(report.directory))"]
        lines += report.slots.map { slot in
            let state = slot.holder.map { "busy: \($0)" } ?? "free"
            return "  slot \(slot.number): \(state)" + (slot.holds.map { ", holds \($0)" } ?? "")
        }
        lines.append("  candidates: \(report.candidates.count) of at most \(report.maxCandidates)")
        lines += report.candidates.map { candidate in
            "    \(candidate.id)  slot \(candidate.slot)  \(candidate.worktree)  \(candidate.hits) hits  value \(candidate.value)" + (candidate.inUse ? "  [in use]" : "")
        }
        if !report.pending.isEmpty {
            lines.append("  pruning would remove: \(report.pending.joined(separator: ", "))")
        }
        return lines.joined(separator: "\n")
    }
}
