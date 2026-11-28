@testable import CacheLBKit

/// A small project: three modules of ten files each, so a change in one is a measurable share of the build.
enum SelectionFixture {
    static let key = BuildKey(container: "project:App.xcodeproj", scheme: "App", configuration: "Debug", toolchain: "27B52")

    static func manifest(_ edits: [String: String] = [:]) -> InputManifest {
        var blobs: [String: String] = [:]
        for module in ["Core", "UI", "App"] {
            for index in 1 ... 10 {
                blobs["Sources/\(module)/File\(index).swift"] = "\(module)\(index)"
            }
        }
        for (path, blob) in edits {
            blobs[path] = blob
        }
        return InputManifest(blobs: blobs)
    }

    static func stored(
        _ id: String,
        slot: Int,
        worktree: String = "/work/other",
        edits: [String: String] = [:],
        key: BuildKey = key,
        actions: [String] = ["build"],
        createdAt: Double = 1000,
        calibration: Double = 1,
    ) -> StoredCandidate {
        StoredCandidate(
            record: CandidateRecord(
                id: id, slot: slot, worktree: worktree, head: "abc", keys: [key], actions: actions,
                createdAt: createdAt, buildMilliseconds: 60000, compiledFiles: 30, calibration: calibration,
            ),
            manifest: manifest(edits),
        )
    }

    static func request(_ edits: [String: String] = [:], worktree: String = "/work/c", key: BuildKey = key) -> SelectionRequest {
        SelectionRequest(key: key, actions: ["build"], worktree: worktree, manifest: manifest(edits))
    }

    static func free(_ numbers: Int...) -> [FreeSlot] {
        numbers.map { FreeSlot(number: $0) }
    }
}
