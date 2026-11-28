import FileManagerProtocol
import Foundation

/// Finds the files inside a step's generated directories, a few levels down without entering fetched or hidden trees.
struct GeneratedFiles {
    private static let maximumDepth = 4

    let fileManager: any FileManagerProtocol
    let reader: FileEntryReader

    init(fileManager: some FileManagerProtocol) {
        self.fileManager = fileManager
        reader = FileEntryReader(fileManager: fileManager)
    }

    /// Every regular file under a directory of `directory` whose name matches one of `outputs`.
    func find(in directory: String, outputs: [String]) throws -> [String] {
        guard !outputs.isEmpty, fileManager.fileExists(atPath: directory) else {
            return []
        }
        return try walk(directory, outputs: outputs, depth: 0)
    }

    private func walk(_ directory: String, outputs: [String], depth: Int) throws -> [String] {
        var found: [String] = []
        for name in try fileManager.contentsOfDirectory(atPath: directory).sorted() {
            let path = directory.appending(name)
            guard !name.hasPrefix("."), name != "node_modules", try reader.entry(at: path)?.kind == .directory else {
                continue
            }
            if outputs.contains(where: { NameGlob.matches($0, name) }) {
                found += try regularFiles(under: path)
            } else if depth < Self.maximumDepth {
                found += try walk(path, outputs: outputs, depth: depth + 1)
            }
        }
        return found
    }

    private func regularFiles(under directory: String) throws -> [String] {
        try fileManager.subpathsOfDirectory(atPath: directory).compactMap { relative in
            let path = directory.appending(relative)
            return try reader.entry(at: path)?.kind == .regular ? path : nil
        }
    }
}
