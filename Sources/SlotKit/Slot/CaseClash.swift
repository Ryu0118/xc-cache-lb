/// Finds paths a case-insensitive volume would merge.
package enum CaseClash {
    /// Two paths that name the same file or folder when case is ignored, if any.
    package static func find(in paths: [String]) -> (String, String)? {
        var seen: [String: String] = [:]
        for path in paths {
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            for depth in 1 ... parts.count {
                let name = parts.prefix(depth).joined(separator: "/")
                let folded = name.lowercased()
                if let other = seen[folded], other != name {
                    return (other, name)
                }
                seen[folded] = name
            }
        }
        return nil
    }
}
