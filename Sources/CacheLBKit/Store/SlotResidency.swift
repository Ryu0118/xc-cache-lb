import FileManagerProtocol
import Foundation

/// What a slot's directory holds right now. The slot is a working copy; this says whether it is still exactly one
/// candidate, which is the only case where restoring that candidate can be skipped.
package struct SlotResidency: Codable, Equatable, Sendable {
    /// The candidate the directory was restored from or published as.
    package var candidate: String?
    /// False from the moment a build starts to change the directory until it has been published, so a build that
    /// failed or died leaves a slot that is never taken for its candidate.
    package var clean: Bool

    package init(candidate: String? = nil, clean: Bool = false) {
        self.candidate = candidate
        self.clean = clean
    }

    /// The candidate the directory still equals, if it does.
    package var intact: String? {
        clean ? candidate : nil
    }
}

/// Reads and writes `residency.json`.
package struct ResidencyStore: Sendable {
    private let fileManager: any FileManagerProtocol

    package init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
    }

    /// The residency at `path`; an unreadable one is a dirty one.
    package func read(at path: String) -> SlotResidency {
        fileManager.contents(atPath: path).flatMap { try? JSONDecoder().decode(SlotResidency.self, from: $0) } ?? SlotResidency()
    }

    /// Writes the residency through a temporary file so a reader never sees half of it.
    package func write(_ residency: SlotResidency, at path: String) throws {
        try AtomicFile(fileManager: fileManager).write(JSONEncoder().encode(residency), to: path)
    }
}
