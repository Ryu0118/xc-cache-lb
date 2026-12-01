/// Who holds a lock, as `status` and `slots list` print it.
package struct HolderInfo: Equatable, Sendable, Codable {
    /// Process that holds it.
    package let pid: Int32
    /// The command it runs and the worktree it runs for.
    package let label: String
    /// How long it has held it.
    package let seconds: Int

    package init(pid: Int32, label: String, seconds: Int) {
        self.pid = pid
        self.label = label
        self.seconds = seconds
    }
}

/// One slot of a repository.
package struct SlotInfo: Equatable, Sendable, Codable {
    /// Slot number.
    package let number: Int
    /// The slot's folder: `src` is the mirrored checkout, `DerivedData` the build data.
    package let path: String
    /// Whether a command holds the slot now.
    package let busy: Bool
    /// Who holds it, when busy.
    package let holder: HolderInfo?
    /// The worktree it was last synced from.
    package let warmFor: String?
    /// The commit it last built.
    package let head: String?
    /// When it was last used, ISO 8601.
    package let lastUsed: String?
    /// Size on disk; only with --sizes.
    package let bytes: Int?

    package init(
        number: Int, path: String, busy: Bool, holder: HolderInfo? = nil, warmFor: String? = nil,
        head: String? = nil, lastUsed: String? = nil, bytes: Int? = nil,
    ) {
        self.number = number
        self.path = path
        self.busy = busy
        self.holder = holder
        self.warmFor = warmFor
        self.head = head
        self.lastUsed = lastUsed
        self.bytes = bytes
    }

    private enum CodingKeys: String, CodingKey {
        case number = "n"
        case path, busy, holder, warmFor, head, lastUsed, bytes
    }
}

/// A repository and its slots.
package struct RepositorySlots: Equatable, Sendable, Codable {
    /// The repository's main checkout.
    package let repository: String
    /// Where its slots live.
    package let directory: String
    /// One entry per slot that exists.
    package let slots: [SlotInfo]

    package init(repository: String, directory: String, slots: [SlotInfo]) {
        self.repository = repository
        self.directory = directory
        self.slots = slots
    }
}

/// The machine-wide cap on heavy commands.
package struct PermitStatus: Equatable, Sendable, Codable {
    /// Heavy commands allowed at once on this Mac.
    package let max: Int
    /// The commands running now.
    package let holders: [HolderInfo]

    package init(max: Int, holders: [HolderInfo]) {
        self.max = max
        self.holders = holders
    }
}

/// Everything `xcslot status` prints.
package struct StatusReport: Equatable, Sendable, Codable {
    /// The folder all slots live in.
    package let root: String
    /// The machine-wide cap.
    package let permits: PermitStatus
    /// Every repository that has slots.
    package let repositories: [RepositorySlots]

    package init(root: String, permits: PermitStatus, repositories: [RepositorySlots]) {
        self.root = root
        self.permits = permits
        self.repositories = repositories
    }
}

/// What `slots remove` did.
package struct RemoveResult: Equatable, Sendable, Codable {
    /// The slots that were removed.
    package let removed: [Int]
    /// The slots a build holds, left alone.
    package let busy: [Int]

    package init(removed: [Int], busy: [Int]) {
        self.removed = removed
        self.busy = busy
    }
}

/// One line of `xcslot doctor`.
package struct DoctorCheck: Equatable, Sendable, Codable {
    /// What was checked.
    package let name: String
    /// Whether it passed.
    package let ok: Bool
    /// What was found.
    package let detail: String
    /// How to fix it, when it failed.
    package let fix: String?

    package init(name: String, ok: Bool, detail: String, fix: String? = nil) {
        self.name = name
        self.ok = ok
        self.detail = detail
        self.fix = fix
    }
}
