/// What a worktree holds that a slot should mirror: the listed files that really exist on disk.
struct MirrorPlan {
    let top: String
    /// Each mirrored path with what is on disk, in git's order.
    let sources: [(path: String, entry: FileEntry)]

    /// git lists a tracked file deleted in the worktree; what is mirrored is what is on disk.
    init(top: String, listed: [String], operations: MirrorOperations) throws {
        self.top = top
        sources = try listed.compactMap { path in
            guard let entry = try operations.reader.entry(at: top.appending(path)), entry.kind != .directory else {
                return nil
            }
            return (path, entry)
        }
    }

    /// Whether two mirrored paths differ only in case, on a slot that lives on a case-insensitive volume. A `.GIT`
    /// lookup finds `.git` only there, and every checkout has a `.git`.
    func hasCaseClash(slotSource: String, reader: FileEntryReader) throws -> Bool {
        guard CaseClash.find(in: sources.map(\.path)) != nil else {
            return false
        }
        return try reader.entry(at: slotSource.appending(".GIT")) != nil
    }

    func caseClashError() -> XcslotError {
        let clash = CaseClash.find(in: sources.map(\.path))
        return XcslotError(
            .usageError,
            "\(clash?.0 ?? "") and \(clash?.1 ?? "") differ only in case, and the slot's volume ignores case",
            hint: "Rename one of them; a case-insensitive Mac cannot hold both",
        )
    }
}
