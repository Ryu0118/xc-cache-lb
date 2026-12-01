import Foundation

/// Tells whether a file is a Mach-O binary by reading only its first four bytes; a framework can be hundreds of
/// megabytes, so the file manager's whole-file read is the wrong tool here.
struct MachOProbe {
    private static let magics: Set<UInt32> = [0xFEED_FACF, 0xCFFA_EDFE, 0xCAFE_BABE, 0xBEBA_FECA]

    /// Whether the file at `path` starts with a Mach-O or fat-binary magic number.
    func isMachO(at path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else {
            return false
        }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 4), header.count == 4 else {
            return false
        }
        return Self.magics.contains(header.reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
    }
}
