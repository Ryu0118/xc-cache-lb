import Testing
@testable import XcslotKit

@Suite("Choosing the slot that is cheapest to rebuild")
struct SlotOrderingTests {
    private func candidate(_ number: Int, source: String? = nil, head: String? = nil, usedAt: Double? = nil) -> SlotCandidate {
        var state = SlotState()
        state.source = source
        state.head = head
        state.usedAt = usedAt
        return SlotCandidate(number: number, state: state)
    }

    @Test("the slot this worktree used last comes first, then fewer changed files, then never built")
    func order() {
        let order = SlotOrdering.order(
            [
                candidate(1, source: "/other", head: "far", usedAt: 5),
                candidate(2),
                candidate(3, source: "/mine", head: "near", usedAt: 1),
                candidate(4, source: "/other", head: "near", usedAt: 2),
            ],
            worktree: "/mine",
        ) { $0 == "near" ? 2 : 90 }
        #expect(order == [3, 4, 1, 2])
    }

    @Test("on a tie the longest-unused slot goes first, so an active agent keeps its slot")
    func tieGoesToLongestUnused() {
        let order = SlotOrdering.order(
            [candidate(1, source: "/a", head: "h", usedAt: 9), candidate(2, source: "/b", head: "h", usedAt: 3)],
            worktree: "/mine",
        ) { _ in 4 }
        #expect(order == [2, 1])
    }

    @Test("a head that git cannot compare ranks behind comparable ones but ahead of never-built slots")
    func unknownDistance() {
        let order = SlotOrdering.order(
            [candidate(1), candidate(2, source: "/a", head: "gone", usedAt: 1), candidate(3, source: "/b", head: "ok", usedAt: 1)],
            worktree: "/mine",
        ) { $0 == "ok" ? 10 : nil }
        #expect(order == [3, 2, 1])
    }
}
