@testable import XcslotKit
import Foundation

/// A scratch folder removed when the value goes away; its path is resolved, because macOS's temp folder is a symlink.
final class TemporaryDirectory: Sendable {
    let path: String

    init() throws {
        let base = URL(filePath: RealPath.of(NSTemporaryDirectory()))
        let url = base.appending(path: "xcslot-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        path = url.path(percentEncoded: false)
    }

    deinit {
        try? FileManager.default.removeItem(atPath: path)
    }

    func write(_ files: [String: String]) throws {
        for (name, content) in files {
            let url = URL(filePath: path).appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: url)
        }
    }
}
