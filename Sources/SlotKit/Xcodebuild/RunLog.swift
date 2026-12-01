import FileManagerProtocol
import Foundation
import Synchronization

/// The full log of one run, written as the output streams by. It appends through a file handle because a build log can
/// run to hundreds of megabytes, which the file manager's whole-file API would have to hold in memory.
final class RunLog: Sendable {
    private let handle: FileHandle?
    private let lock = Mutex(())

    init(path: String, fileManager: some FileManagerProtocol) {
        _ = fileManager.createFile(atPath: path, contents: Data())
        handle = FileHandle(forWritingAtPath: path)
    }

    func append(_ data: Data) {
        lock.withLock { _ in
            // A log that cannot be written is not worth failing the build for; the output still reaches the caller.
            try? handle?.write(contentsOf: data)
        }
    }

    func close() {
        lock.withLock { _ in
            try? handle?.close()
        }
    }
}
