/// What xcslot remembers about a slot between runs. It is a cache of what a sync would find again, so a state that
/// cannot be read means "compare everything".
package struct SlotState: Equatable, Sendable, Codable {
    /// The worktree this slot was last synced from.
    package var source: String?
    /// The commit it was last synced to.
    package var head: String?
    /// When it was last used, in milliseconds since the epoch.
    package var usedAt: Double?
    /// Per prepare step that ran in this slot: the key of the inputs it was given and of the inputs it left.
    package var prepared: [String: [String]] = [:]
    /// Size and mtime of every mirrored file on both sides, as of the last sync.
    package var files: [String: FileMirror] = [:]

    package init() {}

    private enum CodingKeys: String, CodingKey {
        case source, head, usedAt, prepared, files
    }

    /// Reads a state, accepting a prepare key written as a single string by older versions.
    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        source = try container.decodeIfPresent(String.self, forKey: .source)
        head = try container.decodeIfPresent(String.self, forKey: .head)
        usedAt = try container.decodeIfPresent(Double.self, forKey: .usedAt)
        files = try container.decodeIfPresent([String: FileMirror].self, forKey: .files) ?? [:]
        prepared = try Self.decodePrepared(container)
    }

    private static func decodePrepared(_ container: KeyedDecodingContainer<CodingKeys>) throws -> [String: [String]] {
        if let current = try? container.decodeIfPresent([String: [String]].self, forKey: .prepared) {
            return current
        }
        let legacy = try container.decodeIfPresent([String: String].self, forKey: .prepared) ?? [:]
        return legacy.mapValues { [$0] }
    }
}
