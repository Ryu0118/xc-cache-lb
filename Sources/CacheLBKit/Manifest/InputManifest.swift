/// The build inputs of a worktree: every file a slot mirrors, with its git blob id. A modified or untracked file has
/// the blob id its content would have, so the same content is the same id whether or not it is committed.
package struct InputManifest: Codable, Equatable, Sendable {
    /// Blob id by path relative to the worktree.
    package var blobs: [String: String]

    package init(blobs: [String: String] = [:]) {
        self.blobs = blobs
    }

    /// The paths whose content differs between the two manifests, including files only one of them has.
    package func changes(from other: InputManifest) -> [String] {
        Set(blobs.keys).union(other.blobs.keys).filter { blobs[$0] != other.blobs[$0] }.sorted()
    }
}
