@testable import CacheLBKit
import Foundation
@testable import SlotKit

/// A volume whose free space grows by `unit` for every candidate folder that has really been deleted since the fake was
/// made. A folder that was only moved to the trash still holds its space, as on a real disk, so a pruner that measures
/// before it has deleted anything sees no change.
struct FakeDiskSpace: FreeSpaceReading {
    private let candidates: String
    private let trash: String
    private let initialFolders: Int
    private let baseFree: Int64?
    private let unit: Int64
    private let volume: Int64?

    /// Free space is `baseFree` while every candidate present now is still there; nil makes it unreadable.
    init(repositoryFolder: String, baseFree: Int64?, unit: Int64 = 10 << 30, volume: Int64? = nil) {
        candidates = repositoryFolder.appending("candidates")
        trash = repositoryFolder.appending("trash")
        self.baseFree = baseFree
        self.unit = unit
        self.volume = volume
        initialFolders = Self.folders(candidates: candidates, trash: trash)
    }

    func availableBytes(at path: String) -> Int64? {
        guard let baseFree else { return nil }
        return baseFree + Int64(initialFolders - Self.folders(candidates: candidates, trash: trash)) * unit
    }

    func volumeBytes(at path: String) -> Int64? {
        volume
    }

    private static func folders(candidates: String, trash: String) -> Int {
        let saved = ((try? FileManager.default.contentsOfDirectory(atPath: candidates)) ?? []).filter { !$0.hasPrefix(".") }
        let discarded = (try? FileManager.default.contentsOfDirectory(atPath: trash)) ?? []
        return saved.count + discarded.count
    }
}
