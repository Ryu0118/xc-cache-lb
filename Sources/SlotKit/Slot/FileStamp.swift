/// Size, mtime (milliseconds) and mode of one file, as recorded at the last sync.
package struct FileStamp: Equatable, Sendable, Codable {
    /// Size in bytes.
    package let size: Double
    /// Modification time in milliseconds since the epoch.
    package let mtime: Double
    /// File mode, or -1 for a state written before the mode was kept (the file is then compared by content once).
    package let mode: Double

    package init(size: Double, mtime: Double, mode: Double) {
        self.size = size
        self.mtime = mtime
        self.mode = mode
    }

    /// Reads `[size, mtime, mode]`, or the older `[size, mtime]`.
    package init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        size = try container.decode(Double.self)
        mtime = try container.decode(Double.self)
        mode = container.isAtEnd ? -1 : try container.decode(Double.self)
    }

    /// Writes `[size, mtime, mode]`.
    package func encode(to encoder: any Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(size)
        try container.encode(mtime)
        try container.encode(mode)
    }
}

/// What a mirrored file looked like on both sides when the last sync finished.
package struct FileMirror: Equatable, Sendable, Codable {
    /// The worktree's copy.
    package let source: FileStamp
    /// The slot's copy.
    package let destination: FileStamp

    package init(source: FileStamp, destination: FileStamp) {
        self.source = source
        self.destination = destination
    }

    private enum CodingKeys: String, CodingKey {
        case source = "src"
        case destination = "dst"
    }
}
