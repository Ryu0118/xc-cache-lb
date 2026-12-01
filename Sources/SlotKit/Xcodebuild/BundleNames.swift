/// Which folder names are bundles that hold code.
enum BundleNames {
    /// `.app`, `.appex`, `.framework` or `.xctest`.
    static func isBundle(_ name: String) -> Bool {
        [".app", ".appex", ".framework", ".xctest"].contains { name.hasSuffix($0) }
    }
}
