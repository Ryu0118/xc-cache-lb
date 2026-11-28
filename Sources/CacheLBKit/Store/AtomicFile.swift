import FileManagerProtocol
import Foundation
import XcslotKit

/// Writes a file so that a reader sees the old content or the new, never half of it.
struct AtomicFile {
    let fileManager: any FileManagerProtocol

    func write(_ data: Data, to path: String) throws {
        try fileManager.createDirectory(atPath: path.parentPath, withIntermediateDirectories: true)
        let temporary = "\(path).\(UUID().uuidString).tmp"
        guard fileManager.createFile(atPath: temporary, contents: data) else {
            throw XcslotError(.syncFailed, "Could not write \(path)")
        }
        if fileManager.fileExists(atPath: path) {
            try fileManager.removeItem(atPath: path)
        }
        try fileManager.moveItem(atPath: temporary, toPath: path)
    }
}
