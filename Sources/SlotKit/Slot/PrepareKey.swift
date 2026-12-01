import CryptoKit
import FileManagerProtocol
import Foundation

/// The key that says whether a prepare step's inputs are the ones it last ran with.
struct PrepareKey {
    let fileManager: any FileManagerProtocol

    /// A digest of the command, its salt and the path and content of every input.
    func key(for step: PrepareStep) -> String {
        var hash = SHA256()
        hash.update(data: Data(step.argv.joined(separator: "\0").utf8))
        hash.update(data: Data(step.salt.utf8))
        for path in step.inputs.sorted() {
            hash.update(data: Data(path.utf8))
            hash.update(data: Data([0]))
            if let content = fileManager.contents(atPath: path) {
                hash.update(data: content)
            }
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
