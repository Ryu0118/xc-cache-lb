/// How a changed file bears on a build.
enum InputKind {
    /// Changes the plan for the whole build: project files, package manifests, build setting files.
    case global
    /// Compiled; a change recompiles it, what depends on it in its module, and possibly other targets.
    case source
    /// Processed or copied; a change redoes only that step.
    case resource
    /// Never read by a build.
    case inert

    private static let sourceExtensions: Set = ["swift", "m", "mm", "c", "cc", "cpp", "cxx", "h", "hpp", "metal"]
    private static let inertExtensions: Set = ["md", "markdown", "txt", "rtf", "yml", "yaml", "gitignore", "gitattributes"]
    private static let globalNames: Set = ["project.pbxproj", "Package.swift", "Package.resolved", "Podfile.lock", "contents.xcworkspacedata"]

    /// The folder a package manifest or lock file belongs to when it is not at the root: a change to it puts that
    /// package's targets in question, not the whole build. Nil for everything else and for root-level files.
    static func packageScope(of path: String) -> String? {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count > 1, ["Package.swift", "Package.resolved", "Podfile.lock"].contains(parts[parts.count - 1]) else {
            return nil
        }
        return parts.dropLast().joined(separator: "/")
    }

    /// The kind of the file at `path`.
    static func of(_ path: String) -> InputKind {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        let ext = name.split(separator: ".").last.map(String.init) ?? ""
        if globalNames.contains(name) || ext == "xcconfig" {
            return .global
        }
        if sourceExtensions.contains(ext) {
            return .source
        }
        return inertExtensions.contains(ext) ? .inert : .resource
    }
}
