/// The ways macOS spells one path.
package enum PathSpellings {
    /// macOS reaches /var, /tmp and /etc through /private, and tools print either form of the same path.
    package static func of(_ path: String) -> [String] {
        for system in ["/var/", "/tmp/", "/etc/"] where path.hasPrefix("/private" + system) {
            return [path, String(path.dropFirst("/private".count))]
        }
        return [path]
    }
}
