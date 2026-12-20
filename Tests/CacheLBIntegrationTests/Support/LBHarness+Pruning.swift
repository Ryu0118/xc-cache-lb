@testable import CacheLBKit
import Foundation
@testable import SlotKit
import Testing

extension LBHarness {
    /// The ids of `count` candidates of different build keys, saved by real builds in `repo`, oldest first.
    func saveCandidates(_ count: Int, in repo: String) async throws -> [String] {
        var saved: [String] = []
        for index in 0 ..< count {
            // Before the first build the repository's folder does not exist yet, so there is nothing saved.
            let before = Set((try? candidateIDs()) ?? [])
            let result = await build(in: repo, ["-configuration", "Config\(index)"])
            #expect(result.code == 0)
            saved += try candidateIDs().filter { !before.contains($0) }
        }
        #expect(saved.count == count)
        return saved
    }

    /// A pruner over the repository's real candidates, measuring free space through `space`.
    func pruner(repository: String, space: some FreeSpaceReading, policy: StoragePolicy) throws -> CandidatePruner {
        let folder = try repositoryFolder()
        let layout = LBLayout(repository: Repository(worktree: repository, main: repository, directory: folder))
        let cloner = ApfsCloner(fileManager: FileManager.default)
        let lock = DirectoryLock(fileManager: FileManager.default, processes: SysctlProcessTable(), clock: SystemClock(), pid: ProcessInfo.processInfo.processIdentifier)
        return CandidatePruner(
            layout: layout, store: CandidateStore(layout: layout, fileManager: FileManager.default, cloner: cloner),
            leases: CandidateLeases(lock: lock, layout: layout, fileManager: FileManager.default),
            residency: ResidencyStore(fileManager: FileManager.default), lock: lock, space: space, clock: SystemClock(), policy: policy,
        )
    }

    /// Rewrites what a candidate's record says about when it was made and how much it was used (milliseconds since the epoch).
    func setUsage(_ id: String, createdAt: Double, lastPickedAt: Double, hits: Int) throws {
        let meta = try repositoryFolder().appending("candidates", id, "meta.json")
        let data = try #require(FileManager.default.contents(atPath: meta))
        var record = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        record["createdAt"] = createdAt
        record["lastPickedAt"] = lastPickedAt
        record["hits"] = hits
        try JSONSerialization.data(withJSONObject: record).write(to: URL(filePath: meta))
    }
}

extension LBHarness {
    /// Marks every slot's directory as no longer equal to any candidate, as a later build in each slot would.
    func vacateSlots() throws {
        let folder = try repositoryFolder()
        let slots = try FileManager.default.contentsOfDirectory(atPath: folder).filter { Int($0) != nil }
        for slot in slots {
            try Data(#"{"clean":false}"#.utf8).write(to: URL(filePath: folder.appending(slot, "residency.json")))
        }
    }
}
