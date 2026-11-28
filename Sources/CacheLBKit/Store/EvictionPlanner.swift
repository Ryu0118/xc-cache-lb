import Foundation

/// Why a candidate is removed.
package enum EvictionReason: String, Codable, Sendable {
    case expired
    case slotOverCapacity = "slot_over_capacity"
    case overCapacity = "over_capacity"
    case lowDiskSpace = "low_disk_space"
}

/// A candidate to remove and why.
package struct Eviction: Equatable, Sendable {
    /// The candidate.
    package let id: String
    /// The reason.
    package let reason: EvictionReason
}

/// Decides what to remove. It never names a leased candidate, and it keeps the newest candidate of every build key
/// for as long as the limits allow: those are the only ones that can serve a build of that kind at all.
package struct EvictionPlanner: Sendable {
    private static let millisecondsPerDay = 86_400_000.0
    private static let halfLifeDays = 3.0

    private let policy: StoragePolicy
    private let now: Double

    package init(policy: StoragePolicy, now: Double) {
        self.policy = policy
        self.now = now
    }

    /// How worth keeping a candidate is: used often, saved a lot, and used lately. Each newer candidate of the same
    /// worktree at the same slot divides it by four: one worktree iterating on its own builds must not push other
    /// worktrees' candidates out of a slot with a stream of near-identical ones.
    package func value(of record: CandidateRecord, among records: [CandidateRecord] = []) -> Double {
        let age = max(0, now - record.lastPickedAt) / Self.millisecondsPerDay
        let newer = records.filter { $0.slot == record.slot && $0.worktree == record.worktree && $0.createdAt > record.createdAt }.count
        return (1 + Double(record.hits) + record.savedUnits / 10) * pow(0.5, age / Self.halfLifeDays) / pow(4, Double(newer))
    }

    /// The removals that bring `records` within the policy, in order.
    package func plan(_ records: [CandidateRecord], leased: Set<String>) -> [Eviction] {
        var kept = records
        var evictions: [Eviction] = []
        let newest = newestPerKey(records)
        for record in records where isExpired(record) && !leased.contains(record.id) && !newest.contains(record.id) {
            evictions.append(Eviction(id: record.id, reason: .expired))
        }
        kept.removeAll { record in evictions.contains { $0.id == record.id } }
        for slot in Set(kept.map(\.slot)).sorted() {
            while kept.filter({ $0.slot == slot }).count > policy.maxPerSlot,
                  let victim = victim(in: kept.filter { $0.slot == slot }, leased: leased, newest: newest)
            {
                evictions.append(Eviction(id: victim.id, reason: .slotOverCapacity))
                kept.removeAll { $0.id == victim.id }
            }
        }
        while kept.count > policy.maxCandidates, let victim = victim(in: kept, leased: leased, newest: newest) {
            evictions.append(Eviction(id: victim.id, reason: .overCapacity))
            kept.removeAll { $0.id == victim.id }
        }
        return evictions
    }

    /// The least valuable candidate that may go: a leased one never, the newest of its key only when nothing else is left.
    package func victim(in records: [CandidateRecord], leased: Set<String>, newest: Set<String>) -> CandidateRecord? {
        let free = records.filter { !leased.contains($0.id) }
        let spare = free.filter { !newest.contains($0.id) }
        return (spare.isEmpty ? free : spare).min { lhs, rhs in
            let (left, right) = (value(of: lhs, among: records), value(of: rhs, among: records))
            return left != right ? left < right : lhs.id < rhs.id
        }
    }

    /// The newest candidate of each build key.
    package func newestPerKey(_ records: [CandidateRecord]) -> Set<String> {
        var newest: [BuildKey: CandidateRecord] = [:]
        for record in records {
            for key in record.keys where (newest[key]?.createdAt ?? -1) < record.createdAt {
                newest[key] = record
            }
        }
        return Set(newest.values.map(\.id))
    }

    private func isExpired(_ record: CandidateRecord) -> Bool {
        (now - record.lastPickedAt) / Self.millisecondsPerDay > policy.maxAgeDays
    }
}
