import FileManagerProtocol
import Foundation

/// Reads and writes what builds taught about a repository. A lost update from two builds finishing together only
/// delays learning something, so there is no lock.
package struct KnowledgeStore: Sendable {
    private let fileManager: any FileManagerProtocol

    package init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
    }

    /// The knowledge at `path`; none yet, or an unreadable file, is empty knowledge.
    package func read(at path: String) -> BuildKnowledge {
        fileManager.contents(atPath: path).flatMap { try? JSONDecoder().decode(BuildKnowledge.self, from: $0) } ?? BuildKnowledge()
    }

    /// Writes the knowledge.
    package func write(_ knowledge: BuildKnowledge, at path: String) throws {
        try AtomicFile(fileManager: fileManager).write(JSONEncoder().encode(knowledge), to: path)
    }
}
