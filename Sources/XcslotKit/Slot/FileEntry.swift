import FileManagerProtocol
import Foundation

/// What `lstat` says about one path: the kind of thing, and the numbers a sync compares.
struct FileEntry: Equatable {
    enum Kind {
        case regular, directory, symlink, other
    }

    let kind: Kind
    let size: Double
    /// Modification time in milliseconds since the epoch.
    let mtime: Double
    /// Type and permission bits together, like `st_mode`.
    let mode: Double
    let inode: UInt64
    let device: Int

    var stamp: FileStamp {
        FileStamp(size: size, mtime: mtime, mode: mode)
    }

    var permissions: Int {
        Int(mode) & 0o7777
    }
}

/// Reads `FileEntry` values through the injected file manager.
struct FileEntryReader {
    let fileManager: any FileManagerProtocol

    /// The entry at `path` without following a symlink, or nil when nothing is there. A listed path under what is now
    /// a file is gone, like a missing one; any other failure (a folder that cannot be read) is thrown.
    func entry(at path: String) throws -> FileEntry? {
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: path)
        } catch {
            if Self.isMissing(error) {
                return nil
            }
            throw error
        }
        let kind = Self.kind(of: attributes[.type] as? FileAttributeType)
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0
        return FileEntry(
            kind: kind,
            size: (attributes[.size] as? NSNumber)?.doubleValue ?? 0,
            mtime: ((attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0) * 1000,
            mode: Double(Self.typeBits(of: kind) | permissions),
            inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
            device: (attributes[.systemNumber] as? NSNumber)?.intValue ?? 0
        )
    }

    private static func isMissing(_ error: any Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(nsError.code) {
            return true
        }
        let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
        return [nsError, underlying].contains { $0?.domain == NSPOSIXErrorDomain && [ENOENT, ENOTDIR].contains(Int32($0?.code ?? 0)) }
    }

    private static func kind(of type: FileAttributeType?) -> FileEntry.Kind {
        switch type {
        case .typeRegular: .regular
        case .typeDirectory: .directory
        case .typeSymbolicLink: .symlink
        default: .other
        }
    }

    private static func typeBits(of kind: FileEntry.Kind) -> Int {
        switch kind {
        case .regular: 0o100_000
        case .directory: 0o040_000
        case .symlink: 0o120_000
        case .other: 0
        }
    }
}
