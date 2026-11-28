import XcslotKit

/// How a repository's slots read in a terminal.
enum SlotRendering {
    /// One repository and its slots as lines of text.
    static func render(_ repository: RepositorySlots) -> String {
        var lines = ["\(repository.repository)  (\(repository.directory))"]
        for slot in repository.slots {
            let who = slot.holder.map { "busy: \($0.label), \($0.seconds)s, pid \($0.pid)" } ?? "free"
            let warm = slot.warmFor.map { "; warm for \($0) @ \(slot.head.map { String($0.prefix(9)) } ?? "")" } ?? "; never built"
            let size = slot.bytes.map { "; \(String(format: "%.1f", Double($0) / 1e9)) GB" } ?? ""
            lines.append("  slot \(slot.number): \(who)\(warm)\(size)")
        }
        if repository.slots.isEmpty {
            lines.append("  no slots yet")
        }
        return lines.joined(separator: "\n")
    }
}
