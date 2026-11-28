import Foundation

/// Describes the slots of a repository folder for `status` and `slots list`.
struct SlotDescriber {
    let dependencies: SlotDependencies

    /// The slots a repository folder holds, with who holds each; `sizes` measures each on disk.
    func describe(directory: String, repository: String? = nil, sizes: Bool) async -> RepositorySlots {
        let lock = dependencies.lock
        let states = SlotStateStore(fileManager: dependencies.fileManager)
        let housekeeper = SlotHousekeeper(
            fileManager: dependencies.fileManager, lock: lock, git: dependencies.git, clock: dependencies.clock,
        )
        var slots: [SlotInfo] = []
        for number in housekeeper.slotNumbers(in: directory) {
            let paths = SlotPaths(repositoryDirectory: directory, number: number)
            let state = states.read(at: paths.state)
            let owner = lock.holder(of: paths.lock)
            await slots.append(SlotInfo(
                number: number,
                path: paths.directory,
                busy: owner != nil,
                holder: owner.map(holder),
                warmFor: state.source,
                head: state.head,
                lastUsed: state.usedAt.map(Self.iso),
                bytes: sizes ? size(of: paths.directory) : nil,
            ))
        }
        return RepositorySlots(
            repository: repository ?? states.mainCheckout(of: directory) ?? "unknown",
            directory: directory,
            slots: slots,
        )
    }

    /// A lock's owner as `status` prints it.
    func holder(_ owner: LockOwner) -> HolderInfo {
        HolderInfo(pid: owner.pid, label: owner.label, seconds: Int(((dependencies.clock.now() - owner.since) / 1000).rounded()))
    }

    private func size(of path: String) async -> Int? {
        guard let result = try? await dependencies.tools.run(["du", "-sk", path], in: nil), result.code == 0,
              let kilobytes = Int(result.standardOutput.split(whereSeparator: \.isWhitespace).first ?? "")
        else {
            return nil
        }
        return kilobytes * 1024
    }

    private static func iso(_ milliseconds: Double) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date(timeIntervalSince1970: milliseconds / 1000))
    }
}
