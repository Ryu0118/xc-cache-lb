import XcslotKit

/// A slot taken for a build, and what it starts from.
package struct SlotPlacement: Sendable {
    /// The slot, whose lock this build holds.
    package let slot: SlotPaths
    /// The option chosen: the candidate to start from, or nothing.
    package let option: RankedOption
    /// The lease on the candidate, to give back when the build is over.
    package let lease: String?
}
