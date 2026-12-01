/// What a sync did to a slot.
package struct SyncResult: Equatable, Sendable {
    /// Files mirrored in total.
    package let files: Int
    /// Files rewritten or re-moded.
    package let changed: Int
    /// Files removed from the slot.
    package let removed: Int

    package init(files: Int, changed: Int, removed: Int) {
        self.files = files
        self.changed = changed
        self.removed = removed
    }
}
