import CryptoKit
import Foundation

/// SHA-256 as lowercase hex, the form prepare keys are kept in.
enum FileDigest {
    /// The digest of `data`.
    static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
