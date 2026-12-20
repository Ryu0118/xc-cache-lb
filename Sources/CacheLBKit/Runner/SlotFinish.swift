import Foundation
import SlotKit

/// What happens after a build that left reusable build data (`BuildLogDigest.leavesReusableBuild`): one that succeeded,
/// or whose only failures were its tests or code signing. What it taught is kept, and the slot is saved as a candidate
/// unless the build changed nothing. A build that failed to build never gets here, so it never replaces or adds a candidate.
struct SlotFinish {
    /// A candidate is never ranked more than this many times farther than its estimate.
    private static let mostOvershoot = 3.0

    let parts: ExecutionParts
    let build: PreparedBuild
    let placement: SlotPlacement
    let started: Double
    /// The candidate the build actually started from, nil for a cold start.
    let startedFrom: CandidateRecord?

    func complete(digest: BuildLogDigest) {
        learn(digest)
        let parent = startedFrom.flatMap { parts.store.stored($0.id) }.map(credit(digest))
        if let parent, isNoOp(digest, parent: parent) {
            markClean(parent.record.id)
            return
        }
        publish(digest: digest, parent: parent?.record)
        report(parts.pruner.prune())
    }

    /// Counts a successful start from `stored`: it was picked, it saved work, and what the build compiled is compared
    /// with what was estimated, so a candidate that keeps costing more than it promised is ranked farther next time.
    private func credit(_ digest: BuildLogDigest) -> (StoredCandidate) -> StoredCandidate {
        { stored in
            var record = stored.record
            let option = placement.option
            record.hits += 1
            record.lastPickedAt = parts.dependencies.clock.now()
            record.savedUnits += max(0, option.estimate.total - option.cost)
            let overshoot = min(max(Double(digest.compiled.count + 1) / (option.estimate.units + 1), 1), Self.mostOvershoot)
            record.calibration = record.hits == 1 ? overshoot : (record.calibration + overshoot) / 2
            try? parts.store.update(record)
            return StoredCandidate(record: record, manifest: stored.manifest)
        }
    }

    private func learn(_ digest: BuildLogDigest) {
        var knowledge = parts.knowledge.read(at: parts.layout.knowledge)
        knowledge.learn(digest)
        try? parts.knowledge.write(knowledge, at: parts.layout.knowledge)
    }

    /// A build that compiled nothing on an identical tree left the slot as good as its candidate.
    private func isNoOp(_ digest: BuildLogDigest, parent: StoredCandidate) -> Bool {
        digest.compiled.isEmpty && parent.manifest == build.manifest
            && parent.record.keys.contains(build.parsed.key) && build.parsed.actions.isSubset(of: parent.record.actions)
    }

    private func markClean(_ id: String) {
        try? parts.residency.write(SlotResidency(candidate: id, clean: true), at: parts.layout.residency(of: placement.slot))
    }

    private func publish(digest: BuildLogDigest, parent: CandidateRecord?) {
        let now = parts.dependencies.clock.now()
        let record = CandidateRecord(
            id: String(format: "%013.0f-%d-%@", now, placement.slot.number, String(UUID().uuidString.prefix(6))),
            slot: placement.slot.number,
            worktree: build.repository.worktree,
            head: build.head,
            keys: Array(Set((parent?.keys ?? []) + [build.parsed.key])),
            actions: Array(Set((parent?.actions ?? []) + build.parsed.actions)).sorted(),
            createdAt: now,
            buildMilliseconds: now - started,
            compiledFiles: digest.compiled.count,
        )
        do {
            try parts.store.publish(record, manifest: build.manifest, from: placement.slot)
            markClean(record.id)
            parts.dependencies.reporter.note("slot \(placement.slot.number): saved as candidate \(record.id)")
        } catch {
            // The build succeeded; failing to keep its cache must not turn that into a failure.
            parts.dependencies.reporter.note("could not save the build as a candidate: \(error)")
        }
    }

    private func report(_ evictions: [Eviction]) {
        if !evictions.isEmpty {
            parts.dependencies.reporter.note("removed \(evictions.count) candidates: \(evictions.map { "\($0.id) (\($0.reason.rawValue))" }.joined(separator: ", "))")
        }
    }
}
