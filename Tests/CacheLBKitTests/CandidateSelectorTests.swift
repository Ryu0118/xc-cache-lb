@testable import CacheLBKit
import Testing

@Suite("Choosing the cache a build starts from")
struct CandidateSelectorTests {
    private let selector = CandidateSelector(knowledge: BuildKnowledge())
    private let coreEdit = ["Sources/Core/File1.swift": "core-edit", "Sources/Core/File2.swift": "core-edit2"]

    @Test("The build takes the candidate whose inputs are closer, here B")
    func picksTheCloserCandidateB() throws {
        let a = SelectionFixture.stored("a", slot: 1)
        let b = SelectionFixture.stored("b", slot: 2, edits: coreEdit)
        let request = SelectionFixture.request(coreEdit.merging(["Sources/UI/File1.swift": "ui-edit"]) { $1 })
        let chosen = try #require(selector.choose(request, slots: SelectionFixture.free(1, 2, 3), candidates: [a, b]))
        #expect(chosen.candidate?.id == "b")
    }

    @Test("The same two candidates serve a build that is closer to A, so A is not special")
    func picksTheCloserCandidateA() throws {
        let a = SelectionFixture.stored("a", slot: 1)
        let b = SelectionFixture.stored("b", slot: 2, edits: coreEdit)
        let request = SelectionFixture.request(["Sources/App/File1.swift": "app-edit"])
        let chosen = try #require(selector.choose(request, slots: SelectionFixture.free(1, 2, 3), candidates: [a, b]))
        #expect(chosen.candidate?.id == "a")
    }

    @Test("Rebuilding the tree a candidate was built from costs nothing, whatever else exists")
    func rebuildOfAnUnchangedTree() throws {
        let a = SelectionFixture.stored("a", slot: 1, worktree: "/work/a")
        let b = SelectionFixture.stored("b", slot: 2, edits: coreEdit)
        let chosen = try #require(selector.choose(SelectionFixture.request(worktree: "/work/a"), slots: [FreeSlot(number: 1, resident: "a"), FreeSlot(number: 2)], candidates: [a, b]))
        #expect(chosen.candidate?.id == "a")
        #expect(chosen.cost == 0)
        let restored = try #require(selector.choose(SelectionFixture.request(worktree: "/work/a"), slots: SelectionFixture.free(1, 2), candidates: [a, b]))
        #expect(restored.candidate?.id == "a")
        #expect(restored.cost == restored.estimate.total * RankedOption.restoreShare)
    }

    @Test("A rebuild moves to another candidate when the tree has since come closer to it")
    func rebuildPicksAnotherWhenCloser() throws {
        let a = SelectionFixture.stored("a", slot: 1, worktree: "/work/a")
        let b = SelectionFixture.stored("b", slot: 2, edits: coreEdit)
        let chosen = try #require(selector.choose(SelectionFixture.request(coreEdit, worktree: "/work/a"), slots: SelectionFixture.free(1, 2), candidates: [a, b]))
        #expect(chosen.candidate?.id == "b")
    }

    @Test("A candidate built under another configuration is never chosen, however few files differ")
    func incompatibleCandidateIsExcluded() {
        var release = SelectionFixture.key
        release.configuration = "Release"
        let identical = SelectionFixture.stored("release", slot: 1, key: release)
        let far = SelectionFixture.stored("debug", slot: 2, edits: coreEdit.merging(["Sources/UI/File1.swift": "x", "Sources/App/File1.swift": "y"]) { $1 })
        let ranked = selector.rank(SelectionFixture.request(), slots: SelectionFixture.free(1, 2), candidates: [identical, far])
        #expect(!ranked.contains { $0.candidate?.id == "release" })
        #expect(ranked.first?.candidate?.id == "debug")
    }

    @Test("An uncommitted edit counts: the candidate that holds the same edit is the closer one")
    func uncommittedChangesCount() throws {
        let committed = SelectionFixture.stored("committed", slot: 1)
        let withEdit = SelectionFixture.stored("edited", slot: 2, edits: ["Sources/Core/File1.swift": "wip"])
        let request = SelectionFixture.request(["Sources/Core/File1.swift": "wip"])
        #expect(try #require(selector.choose(request, slots: SelectionFixture.free(1, 2), candidates: [committed, withEdit])).candidate?.id == "edited")
    }

    @Test("An untracked new file counts the same way")
    func untrackedFilesCount() throws {
        let plain = SelectionFixture.stored("plain", slot: 1)
        let withNew = SelectionFixture.stored("new", slot: 2, edits: ["Sources/UI/Added.swift": "n"])
        let request = SelectionFixture.request(["Sources/UI/Added.swift": "n"])
        #expect(try #require(selector.choose(request, slots: SelectionFixture.free(1, 2), candidates: [plain, withNew])).candidate?.id == "new")
    }

    @Test("A busy slot's candidate is not waited for: only free slots are options")
    func busySlotIsNeverAnOption() throws {
        let best = SelectionFixture.stored("best", slot: 1)
        let worse = SelectionFixture.stored("worse", slot: 2, edits: coreEdit)
        let chosen = try #require(selector.choose(SelectionFixture.request(), slots: SelectionFixture.free(2, 3), candidates: [best, worse]))
        #expect(chosen.slot != 1)
        #expect(chosen.candidate?.id == "worse")
    }

    @Test("With no usable candidate a free slot starts cold, in the emptier slot")
    func coldStartUsesTheEmptierSlot() throws {
        let slots = [FreeSlot(number: 1, occupancy: 3), FreeSlot(number: 2, occupancy: 0)]
        let chosen = try #require(selector.choose(SelectionFixture.request(), slots: slots, candidates: []))
        #expect(chosen.candidate == nil)
        #expect(chosen.slot == 2)
        #expect(chosen.estimate.fraction == 1)
    }

    @Test("Equal options go to the build's own worktree, a clearly closer one does not")
    func ownWorktreeBreaksTiesOnly() throws {
        let other = SelectionFixture.stored("other", slot: 1, worktree: "/work/x", createdAt: 5000)
        let own = SelectionFixture.stored("own", slot: 2, worktree: "/work/c", createdAt: 1000)
        let tied = try #require(selector.choose(SelectionFixture.request(), slots: SelectionFixture.free(1, 2), candidates: [other, own]))
        #expect(tied.candidate?.id == "own")
        let farOwn = SelectionFixture.stored("own", slot: 2, worktree: "/work/c", edits: coreEdit)
        let closer = try #require(selector.choose(SelectionFixture.request(), slots: SelectionFixture.free(1, 2), candidates: [other, farOwn]))
        #expect(closer.candidate?.id == "other")
    }

    @Test("A test build after a plain build is a little farther than another plain build")
    func actionDistanceCounts() throws {
        let built = SelectionFixture.stored("built", slot: 1, actions: ["build"])
        var request = SelectionFixture.request()
        request = SelectionRequest(key: request.key, actions: ["test"], worktree: request.worktree, manifest: request.manifest)
        let chosen = try #require(selector.choose(request, slots: SelectionFixture.free(1), candidates: [built]))
        #expect(chosen.actionUnits > 0)
        #expect(chosen.cost < chosen.estimate.total)
    }

    @Test("One source file of difference decides even when the newer candidate is the farther one")
    func oneFileOfDifferenceIsNotATie() {
        let tiny = Dictionary(uniqueKeysWithValues: (1 ... 4).map { ("Sources/Tiny/T\($0).swift", "t\($0)") })
        let nearer = SelectionFixture.stored("nearer", slot: 1, edits: tiny, createdAt: 1000)
        let newer = SelectionFixture.stored("newer", slot: 2, edits: tiny.merging(["Sources/Tiny/T2.swift": "z"]) { $1 }, createdAt: 9000)
        // Against `nearer` one file differs (3 files of work), against `newer` two do (4): a difference of one file.
        let request = SelectionFixture.request(tiny.merging(["Sources/Tiny/T1.swift": "r"]) { $1 })
        let ranked = selector.rank(request, slots: SelectionFixture.free(1, 2), candidates: [nearer, newer])
        #expect(ranked.first?.candidate?.id == "nearer")
        #expect(ranked.first(where: { $0.candidate?.id == "newer" })?.cost == ranked.first.map { $0.cost + 1 })
    }

    @Test("A candidate whose earlier starts compiled far more than estimated is ranked farther than an equal one")
    func pastOvershootCountsAgainstACandidate() throws {
        let reliable = SelectionFixture.stored("reliable", slot: 1, edits: coreEdit, createdAt: 1000)
        let disappointing = SelectionFixture.stored("disappointing", slot: 2, edits: coreEdit, createdAt: 9000, calibration: 3)
        let request = SelectionFixture.request(coreEdit.merging(["Sources/UI/File1.swift": "ui"]) { $1 })
        let ranked = selector.rank(request, slots: SelectionFixture.free(1, 2), candidates: [reliable, disappointing])
        #expect(ranked.first?.candidate?.id == "reliable")
        let slower = try #require(ranked.first { $0.candidate?.id == "disappointing" })
        #expect(slower.cost > ranked[0].cost)
    }

    @Test("History never rewards: a calibration of 1 and the default rank the same")
    func historyDoesNotReward() {
        let fresh = SelectionFixture.stored("fresh", slot: 1)
        let used = SelectionFixture.stored("used", slot: 2, calibration: 1)
        let ranked = selector.rank(SelectionFixture.request(), slots: SelectionFixture.free(1, 2), candidates: [fresh, used])
        #expect(ranked[0].cost == ranked[1].cost)
    }

    @Test("A candidate the slot already holds beats a slightly better one that would have to be restored")
    func residentWinsOverASlightlyBetterRestore() throws {
        let held = SelectionFixture.stored("held", slot: 1, edits: coreEdit, createdAt: 1000)
        let better = SelectionFixture.stored("better", slot: 2, edits: ["Sources/Core/File1.swift": "core-edit"], createdAt: 9000)
        // `better` is 3 files nearer (1 changed file against 2), a tenth of the tree: more than a restore costs.
        let slots = [FreeSlot(number: 1, resident: "held"), FreeSlot(number: 2)]
        let far = try #require(selector.choose(SelectionFixture.request(["Sources/Core/File1.swift": "core-edit"]), slots: slots, candidates: [held, better]))
        #expect(far.candidate?.id == "better")
        // Equal files left: staying put saves the restore.
        let equalBetter = SelectionFixture.stored("equal", slot: 2, edits: coreEdit, createdAt: 9000)
        let tie = try #require(selector.choose(SelectionFixture.request(coreEdit), slots: slots, candidates: [held, equalBetter]))
        #expect(tie.candidate?.id == "held")
        #expect(tie.resident)
    }

    @Test("Restoring costs a candidate a little, and a resident one nothing")
    func restoreIsCharged() throws {
        let stored = SelectionFixture.stored("a", slot: 1)
        let restored = try #require(selector.rank(SelectionFixture.request(), slots: [FreeSlot(number: 1)], candidates: [stored]).first)
        let resident = try #require(selector.rank(SelectionFixture.request(), slots: [FreeSlot(number: 1, resident: "a")], candidates: [stored]).first)
        #expect(resident.cost == 0)
        #expect(restored.cost == restored.estimate.total * RankedOption.restoreShare)
    }
}
