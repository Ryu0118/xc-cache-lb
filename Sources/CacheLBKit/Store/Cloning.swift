import FileManagerProtocol
import Foundation
import XcslotKit

/// Copies a file or a folder tree so that the copy costs next to nothing and the two never affect each other.
package protocol Cloning: Sendable {
    /// Clones `source` to `destination`, which must not exist yet.
    func clone(from source: String, to destination: String) throws
}

/// APFS copy-on-write clones through `clonefile(2)`: a tree of 12,000 files clones in about a third of a second and
/// shares its blocks until either side changes. On a volume that cannot clone it copies, which is correct but slow.
package struct ApfsCloner: Cloning {
    private let fileManager: any FileManagerProtocol

    /// Creates a cloner that falls back to `fileManager`'s copy.
    package init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
    }

    /// Clones `source` to `destination`.
    package func clone(from source: String, to destination: String) throws {
        if clonefile(source, destination, 0) == 0 {
            return
        }
        let code = errno
        guard code == ENOTSUP || code == EXDEV else {
            throw XcslotError(.syncFailed, "Could not clone \(source): \(String(cString: strerror(code)))")
        }
        try fileManager.copyItem(atPath: source, toPath: destination)
    }
}
