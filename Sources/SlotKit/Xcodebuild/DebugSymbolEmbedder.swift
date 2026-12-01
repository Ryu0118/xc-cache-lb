import FileManagerProtocol
import Foundation

/// Debug builds keep their debug info in the slot's object files, which the next build in the slot replaces; a
/// debugger would then show wrong lines. A dSYM made while the slot is still held carries the debug info with the
/// product, and its remapping record points source paths at the worktree.
package struct DebugSymbolEmbedder: Sendable {
    private let fileManager: any FileManagerProtocol
    private let tools: any ToolRunning

    /// Creates an embedder that runs `dsymutil` and `dwarfdump` through `tools`.
    package init(fileManager: some FileManagerProtocol, tools: some ToolRunning) {
        self.fileManager = fileManager
        self.tools = tools
    }

    /// Makes a dSYM for every binary in `products` and returns how many were made.
    package func embed(products: String, slotSource: String, worktree: String) async throws -> Int {
        let binaries = try DebuggableBinaries(fileManager: fileManager).find(in: products)
        let groups = Dictionary(grouping: binaries) { dsym(for: $0, in: products) }
        return try await withThrowingTaskGroup(of: Bool.self) { group in
            for (dsym, members) in groups {
                group.addTask {
                    try await makeDsym(dsym, from: members, slotSource: slotSource, worktree: worktree)
                }
            }
            var made = 0
            for try await done in group where done {
                made += 1
            }
            return made
        }
    }

    /// Where a binary's dSYM goes: beside the outermost bundle that holds it. A file added inside a signed bundle
    /// breaks its seal, and a debugger looks for `<Bundle>.dSYM` next to the bundle anyway.
    func dsym(for binary: String, in products: String) -> String {
        let parts = (PathMath.relative(binary, to: products) ?? binary).split(separator: "/").map(String.init)
        guard let outer = parts.firstIndex(where: BundleNames.isBundle) else {
            return binary + ".dSYM"
        }
        return products.appending(parts[...outer].joined(separator: "/")) + ".dSYM"
    }

    private func makeDsym(_ dsym: String, from binaries: [String], slotSource: String, worktree: String) async throws -> Bool {
        let result = try await tools.run(["dsymutil"] + binaries + ["-o", dsym], in: nil)
        let empty = result.standardError.components(separatedBy: "no debug symbols in executable").count - 1 >= binaries.count
        guard result.code == 0, !empty else {
            try? fileManager.removeItem(atPath: dsym)
            return false
        }
        let uuids = try await uuids(of: dsym)
        for uuid in uuids {
            let record = DebugSymbolRemap.plist(slotSource: slotSource, worktree: worktree)
            _ = fileManager.createFile(atPath: dsym.appending("Contents", "Resources", "\(uuid).plist"), contents: Data(record.utf8))
        }
        return !uuids.isEmpty
    }

    private func uuids(of dsym: String) async throws -> [String] {
        let result = try await tools.run(["dwarfdump", "--uuid", dsym], in: nil)
        return result.standardOutput.split(separator: "\n").compactMap { line in
            guard line.hasPrefix("UUID: ") else {
                return nil
            }
            return line.dropFirst("UUID: ".count).split(separator: " ").first.map(String.init)
        }
    }
}
