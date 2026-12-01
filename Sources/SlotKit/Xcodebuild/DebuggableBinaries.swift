import FileManagerProtocol
import Foundation

/// Finds the binaries of a products folder that carry code and can have a dSYM.
struct DebuggableBinaries {
    let fileManager: any FileManagerProtocol
    let probe = MachOProbe()

    /// The binaries that carry code: plain executables and libraries outside bundles, at any depth, and inside each
    /// bundle (flat, or laid out as on macOS) the executable plus, in Debug builds, the `*.debug.dylib` that holds the
    /// code.
    func find(in products: String) throws -> [String] {
        guard fileManager.fileExists(atPath: products) else {
            return []
        }
        var found: [String] = []
        try walk(products, inBundle: false, into: &found)
        return found
    }

    private func walk(_ directory: String, inBundle: Bool, into found: inout [String]) throws {
        if !inBundle {
            try collectMachO(in: directory, into: &found)
        }
        for name in try fileManager.contentsOfDirectory(atPath: directory).sorted() where !name.hasSuffix(".dSYM") {
            let path = directory.appending(name)
            guard isDirectory(path) else {
                continue
            }
            let bundle = BundleNames.isBundle(name)
            if bundle {
                for base in [path, path.appending("Contents", "MacOS"), path.appending("Versions", "A")]
                    where fileManager.fileExists(atPath: base)
                {
                    try collectMachO(in: base, into: &found)
                }
            }
            try walk(path, inBundle: inBundle || bundle, into: &found)
        }
    }

    private func collectMachO(in directory: String, into found: inout [String]) throws {
        for name in try fileManager.contentsOfDirectory(atPath: directory).sorted() where !name.hasSuffix(".o") {
            let path = directory.appending(name)
            if !isDirectory(path), isRegularFile(path), probe.isMachO(at: path), !found.contains(path) {
                found.append(path)
            }
        }
    }

    private func isDirectory(_ path: String) -> Bool {
        (try? fileManager.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeDirectory
    }

    private func isRegularFile(_ path: String) -> Bool {
        (try? fileManager.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeRegular
    }
}
