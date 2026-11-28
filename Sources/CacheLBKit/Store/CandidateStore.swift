import FileManagerProtocol
import Foundation
import XcslotKit

/// The saved candidates of one repository. A candidate is published whole or not at all: it is built in a hidden
/// folder and renamed into place, so a reader or a crash never sees half of one.
package struct CandidateStore: Sendable {
    private let layout: LBLayout
    private let fileManager: any FileManagerProtocol
    private let cloner: any Cloning

    /// Creates a store over `layout`.
    package init(layout: LBLayout, fileManager: some FileManagerProtocol, cloner: some Cloning) {
        self.layout = layout
        self.fileManager = fileManager
        self.cloner = cloner
    }

    /// Every published candidate with its inputs; one that cannot be read is skipped.
    package func all() -> [StoredCandidate] {
        let names = (try? fileManager.contentsOfDirectory(atPath: layout.candidates)) ?? []
        return names.filter { !$0.hasPrefix(".") }.compactMap { stored($0) }
    }

    /// The candidate `id`, or nil when it is gone or unreadable.
    package func stored(_ id: String) -> StoredCandidate? {
        let folder = layout.candidate(id)
        guard let meta = fileManager.contents(atPath: folder.meta).flatMap({ try? JSONDecoder().decode(CandidateRecord.self, from: $0) }),
              let manifest = fileManager.contents(atPath: folder.manifest).flatMap({ try? JSONDecoder().decode(InputManifest.self, from: $0) })
        else {
            return nil
        }
        return StoredCandidate(record: meta, manifest: manifest)
    }

    /// Saves the slot's directory as a candidate. The slot must not change until this returns.
    package func publish(_ record: CandidateRecord, manifest: InputManifest, from slot: SlotPaths) throws {
        let hidden = layout.candidates.appending(".tmp-\(record.id)")
        let folder = CandidateFolder(directory: hidden)
        try fileManager.createDirectory(atPath: hidden, withIntermediateDirectories: true)
        do {
            try cloner.clone(from: slot.source, to: folder.source)
            try cloner.clone(from: slot.derivedData, to: folder.derivedData)
            if fileManager.fileExists(atPath: slot.state) {
                try cloner.clone(from: slot.state, to: folder.state)
            }
            let atomic = AtomicFile(fileManager: fileManager)
            try atomic.write(JSONEncoder().encode(manifest), to: folder.manifest)
            try atomic.write(JSONEncoder().encode(record), to: folder.meta)
            try fileManager.moveItem(atPath: hidden, toPath: layout.candidate(record.id).directory)
        } catch {
            discard(hidden)
            throw error
        }
    }

    /// Rewrites a candidate's usage counters.
    package func update(_ record: CandidateRecord) throws {
        try AtomicFile(fileManager: fileManager).write(JSONEncoder().encode(record), to: layout.candidate(record.id).meta)
    }

    /// Removes a candidate. The folder is moved out of the way first, so it is gone from the list at once.
    package func remove(_ id: String) {
        discard(layout.candidate(id).directory)
    }

    /// Moves publishing leftovers to the trash: a folder a publish crashed or ran out of disk in is never published
    /// and never listed, so nothing else would remove it. One younger than `grace` may still be being written.
    package func removeAbandoned(now: Double, grace: Double = 3_600_000) {
        for name in (try? fileManager.contentsOfDirectory(atPath: layout.candidates)) ?? [] where name.hasPrefix(".tmp-") {
            // ".tmp-<milliseconds>-<slot>-<random>": the first number is when the publish began.
            let began = name.dropFirst(5).split(separator: "-").first.flatMap { Double($0) } ?? 0
            if now - began > grace {
                discard(layout.candidates.appending(name))
            }
        }
    }

    /// Deletes what was moved to the trash.
    package func emptyTrash() {
        for name in (try? fileManager.contentsOfDirectory(atPath: layout.trash)) ?? [] {
            try? fileManager.removeItem(atPath: layout.trash.appending(name))
        }
    }

    /// Moves a folder to the trash.
    package func discard(_ path: String) {
        guard fileManager.fileExists(atPath: path) else {
            return
        }
        let target = layout.trash.appending(UUID().uuidString)
        try? fileManager.createDirectory(atPath: layout.trash, withIntermediateDirectories: true)
        // A folder that cannot be moved is deleted where it is; either way it is gone from where it was.
        if (try? fileManager.moveItem(atPath: path, toPath: target)) == nil {
            try? fileManager.removeItem(atPath: path)
        }
    }
}
