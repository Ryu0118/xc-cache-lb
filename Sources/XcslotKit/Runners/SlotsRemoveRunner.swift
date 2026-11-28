/// Deletes slots and their build data; the next build in a removed slot is a cold one.
package struct SlotsRemoveRunner: Sendable {
    private let dependencies: SlotDependencies

    /// Creates the runner over the outside world.
    package init(dependencies: SlotDependencies) {
        self.dependencies = dependencies
    }

    /// Removes slot `number`, or every slot with `all`; nothing is deleted without `confirmed`.
    package func run(number: Int?, all: Bool, confirmed: Bool, from: String?) async throws -> RemoveResult {
        let settings = try dependencies.settings()
        let directory = from.map { PathMath.resolve($0, against: dependencies.environment.currentDirectory) }
            ?? dependencies.environment.currentDirectory
        let repository = try await RepositoryResolver(git: dependencies.git).resolve(from: directory, slotsRoot: settings.root)
        let lock = dependencies.lock
        let housekeeper = SlotHousekeeper(
            fileManager: dependencies.fileManager, lock: lock, git: dependencies.git, clock: dependencies.clock,
        )
        let existing = housekeeper.slotNumbers(in: repository.directory)
        guard number != nil || all else {
            throw XcslotError(.usageError, "Name a slot or pass --all", hint: "xcslot slots remove 2 --yes")
        }
        let targets = all ? existing : existing.filter { $0 == number }
        if targets.isEmpty, !all {
            throw XcslotError(
                .slotNotFound,
                "This repository has no slot \(number ?? 0)",
                next: [NextCommand.read(.slotsList, why: "it shows the slots that exist")],
            )
        }
        guard confirmed else {
            throw XcslotError(
                .confirmationRequired,
                "This deletes \(targets.count) slot(s) and their build data",
                hint: "Run the same command with --yes to delete them",
                details: ["slots": .array(targets.map(JSONValue.int))],
                next: [NextCommand.read(.slotsList, why: "it shows what would be deleted, with sizes", flags: [.on("sizes")])],
            )
        }
        var removed: [Int] = []
        for target in targets where await housekeeper.remove(SlotPaths(repositoryDirectory: repository.directory, number: target), main: repository.main) {
            removed.append(target)
        }
        return RemoveResult(removed: removed, busy: targets.filter { !removed.contains($0) })
    }
}
