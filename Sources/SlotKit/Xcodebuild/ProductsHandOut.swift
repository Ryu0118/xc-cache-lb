import FileManagerProtocol
import Foundation

/// Clones built products out of the slot with APFS clones: instant, no space until either side changes, and they
/// outlive the next build in the slot.
package struct ProductsHandOut: Sendable {
    private let fileManager: any FileManagerProtocol
    private let tools: any ToolRunning

    /// Creates a hand-out that clones through `cp -c` run by `tools`.
    package init(fileManager: some FileManagerProtocol, tools: some ToolRunning) {
        self.fileManager = fileManager
        self.tools = tools
    }

    /// A `--products-to` folder is replaced on every build, so it must be new, empty or one xcslot made.
    package func checkDestination(_ destination: String) throws {
        guard fileManager.fileExists(atPath: destination),
              let entries = try? fileManager.contentsOfDirectory(atPath: destination), !entries.isEmpty,
              !fileManager.fileExists(atPath: destination.appending(TreeLister.productsMarker))
        else {
            return
        }
        throw XcslotError(
            .usageError,
            "\(destination) exists and was not created by xcslot",
            hint: "Pass an empty or new directory for the products, or remove this one yourself",
        )
    }

    /// Clones the slot's built products into a `--products-to` folder, which xcslot owns and replaces whole. Returns
    /// whether anything was built to clone.
    package func cloneAll(derivedData: String, to destination: String) async throws -> Bool {
        let products = derivedData.appending("Build", "Products")
        guard fileManager.fileExists(atPath: products) else {
            return false
        }
        try checkDestination(destination)
        if fileManager.fileExists(atPath: destination) {
            try fileManager.removeItem(atPath: destination)
        }
        try fileManager.createDirectory(atPath: destination.parentPath, withIntermediateDirectories: true)
        try await clone(products, to: destination)
        _ = fileManager.createFile(atPath: destination.appending(TreeLister.productsMarker), contents: Data())
        return true
    }

    /// Clones built products into a folder the caller shares with other output: folders merge, and each file or
    /// bundle is replaced whole, so a rebuilt app never keeps a resource it dropped. Anything else stays. Paths
    /// `keep` names are left alone. Returns how many entries were cloned.
    package func merge(from source: String, to destination: String, keep: (String) -> Bool) async throws -> Int {
        guard fileManager.fileExists(atPath: source) else {
            return 0
        }
        try fileManager.createDirectory(atPath: destination, withIntermediateDirectories: true)
        var cloned = 0
        for name in try fileManager.contentsOfDirectory(atPath: source).sorted() {
            let inner = source.appending(name)
            let outer = destination.appending(name)
            if keep(outer) {
                continue
            }
            if isMergeable(name, at: inner) {
                try replaceFileWithFolder(at: outer)
                cloned += try await merge(from: inner, to: outer, keep: keep)
            } else {
                if fileManager.fileExists(atPath: outer) || isSymlink(outer) {
                    try fileManager.removeItem(atPath: outer)
                }
                try await clone(inner, to: outer)
                cloned += 1
            }
        }
        return cloned
    }

    private func isMergeable(_ name: String, at path: String) -> Bool {
        let type = (try? fileManager.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
        return type == .typeDirectory && !BundleNames.isBundle(name) && !name.hasSuffix(".dSYM")
    }

    private func isSymlink(_ path: String) -> Bool {
        ((try? fileManager.attributesOfItem(atPath: path))?[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    private func replaceFileWithFolder(at path: String) throws {
        let type = (try? fileManager.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
        if type != nil, type != .typeDirectory {
            try fileManager.removeItem(atPath: path)
        }
    }

    private func clone(_ source: String, to destination: String) async throws {
        let result = try await tools.run(["cp", "-c", "-R", source, destination], in: nil)
        guard result.code == 0 else {
            throw XcslotError(
                .syncFailed,
                "Could not clone \(source) to \(destination): \(result.standardError.trimmingCharacters(in: .whitespacesAndNewlines))",
            )
        }
    }
}
