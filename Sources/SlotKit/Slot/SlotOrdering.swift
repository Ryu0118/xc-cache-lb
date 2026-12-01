/// A slot and what is remembered about it.
package struct SlotCandidate: Equatable, Sendable {
    /// The slot's number.
    package let number: Int
    /// Its recorded state.
    package let state: SlotState

    package init(number: Int, state: SlotState) {
        self.number = number
        self.state = state
    }
}

/// Which slot to try first: the cheapest rebuild.
package enum SlotOrdering {
    /// The slot this worktree used last, then the warm slot whose last commit differs in the fewest files (the longest
    /// unused on a tie, so an active agent keeps its slot), then slots never built.
    package static func order(
        _ candidates: [SlotCandidate],
        worktree: String,
        filesBetween: (String) -> Int?,
    ) -> [Int] {
        candidates
            .map { (number: $0.number, rank: rank(of: $0, worktree: worktree, filesBetween: filesBetween)) }
            .sorted { lhs, rhs in
                if lhs.rank.files != rhs.rank.files {
                    return lhs.rank.files < rhs.rank.files
                }
                if lhs.rank.usedAt != rhs.rank.usedAt {
                    return lhs.rank.usedAt < rhs.rank.usedAt
                }
                return lhs.number < rhs.number
            }
            .map(\.number)
    }

    private static func rank(
        of candidate: SlotCandidate,
        worktree: String,
        filesBetween: (String) -> Int?,
    ) -> (files: Double, usedAt: Double) {
        if candidate.state.source == worktree {
            return (-1, 0)
        }
        guard let head = candidate.state.head else {
            return (Double.greatestFiniteMagnitude, 0)
        }
        let files = filesBetween(head).map(Double.init) ?? Double.greatestFiniteMagnitude / 2
        return (files, candidate.state.usedAt ?? 0)
    }
}
