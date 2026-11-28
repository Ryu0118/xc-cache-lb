import XcslotKit

/// Puts a slot into the state its chosen candidate describes, before the build touches anything.
struct SlotStart {
    let parts: ExecutionParts
    let build: PreparedBuild
    let placement: SlotPlacement

    func begin() throws {
        let slot = placement.slot
        let path = parts.layout.residency(of: slot)
        let current = parts.residency.read(at: path)
        let target = placement.option.candidate
        // Dirty first: from here on the directory may change, and a build that dies must not leave a slot that still
        // claims to be a candidate.
        try parts.residency.write(SlotResidency(candidate: target?.id, clean: false), at: path)
        guard let target else {
            parts.restorer.empty(slot)
            note("starting cold (nothing saved fits this build)")
            return
        }
        try countPick(of: target)
        if current.intact == target.id {
            note("still holds candidate \(target.id); \(summary)")
            return
        }
        do {
            try parts.restorer.restore(target.id, into: slot)
            note("restored candidate \(target.id) from \(target.worktree); \(summary)")
        } catch {
            parts.restorer.empty(slot)
            note("could not restore candidate \(target.id) (\(error)); starting cold")
        }
    }

    private var summary: String {
        let estimate = placement.option.estimate
        let files = Int(placement.option.cost.rounded())
        return "about \(files) of \(Int(estimate.total)) source files left to compile, \(estimate.changedFiles) files differ"
    }

    private func note(_ line: String) {
        parts.dependencies.reporter.note("slot \(placement.slot.number): \(line)")
    }

    private func countPick(of record: CandidateRecord) throws {
        var picked = record
        picked.hits += 1
        picked.lastPickedAt = parts.dependencies.clock.now()
        picked.savedUnits += max(0, placement.option.estimate.total - placement.option.cost)
        try parts.store.update(picked)
    }
}
