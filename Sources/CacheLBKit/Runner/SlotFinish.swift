import Foundation
import XcslotKit

/// What happens after a successful build: what it taught is kept, and the slot is saved as a candidate unless the
/// build changed nothing. A failed build never gets here, so it never replaces or adds a candidate.
struct SlotFinish {
    let parts: ExecutionParts
    let build: PreparedBuild
    let placement: SlotPlacement
    let started: Double

    func complete(digest: BuildLogDigest) {
        learn(digest)
        let parent = placement.option.candidate.flatMap { parts.store.stored($0.id) }
        if let parent, isNoOp(digest, parent: parent) {
            markClean(parent.record.id)
            return
        }
        publish(digest: digest, parent: parent?.record)
        report(parts.pruner.prune())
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
