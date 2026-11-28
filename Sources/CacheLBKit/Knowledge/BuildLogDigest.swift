import Foundation

/// What a build's log says about the project, read line by line as the build prints it: which files were compiled,
/// which target each belongs to, and which targets depend on which.
package struct BuildLogDigest: Equatable, Sendable {
    /// Files compiled by this build, relative to the worktree.
    package private(set) var compiled: Set<String> = []
    /// The target each compiled file belongs to.
    package private(set) var fileTargets: [String: String] = [:]
    /// Targets by the targets they depend on.
    package private(set) var dependencies: [String: Set<String>] = [:]

    private var currentTarget: String?
    private let worktree: String

    /// A digest of a build of `worktree`; the log shows its files under that path.
    package init(worktree: String) {
        self.worktree = worktree
    }

    /// Reads one line of the log.
    package mutating func feed(_ line: String) {
        let text = line.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("SwiftCompile ") {
            recordCompile(text, prefix: "SwiftCompile ", skipping: 2)
            return
        }
        if text.hasPrefix("CompileC ") {
            recordCompile(text, prefix: "CompileC ", skipping: 1)
            return
        }
        if text.hasPrefix("Target '") {
            currentTarget = Self.qualified(text, target: "Target '", project: "' in project '")
            return
        }
        if text.hasPrefix("➜") {
            recordDependency(text)
        }
    }

    private mutating func recordCompile(_ text: String, prefix: String, skipping: Int) {
        if let source = Self.compiledPath(text, prefix: prefix, skipping: skipping) {
            record(source, target: Self.target(in: text))
        }
    }

    private mutating func recordDependency(_ text: String) {
        if let current = currentTarget, let dependency = Self.qualified(text, target: "dependency on target '", project: "' in project '") {
            dependencies[current, default: []].insert(dependency)
        }
    }

    private mutating func record(_ path: String, target: String?) {
        let prefix = worktree.hasSuffix("/") ? worktree : worktree + "/"
        guard path.hasPrefix(prefix) else {
            return
        }
        let relative = String(path.dropFirst(prefix.count))
        compiled.insert(relative)
        if let target {
            fileTargets[relative] = target
        }
    }

    /// The source path a compile line names: the first word that starts with `/`, after `skipping` words.
    private static func compiledPath(_ text: String, prefix: String, skipping: Int) -> String? {
        let body = text.dropFirst(prefix.count)
        let end = body.range(of: " (in target '")?.lowerBound ?? body.endIndex
        let words = body[..<end].replacingOccurrences(of: "\\ ", with: "\u{0}").split(separator: " ").map { $0.replacingOccurrences(of: "\u{0}", with: " ") }
        return words.dropFirst(skipping).first { $0.hasPrefix("/") && !$0.contains("/DerivedData/") }
    }

    /// The target of a compile line, with its project: a workspace with a Production and a Staging project has the
    /// same target names twice, and they are different targets.
    private static func target(in text: String) -> String? {
        qualified(text, target: "(in target '", project: "' from project '")
    }

    private static func qualified(_ text: String, target: String, project: String) -> String? {
        guard let name = quoted(text, after: target) else {
            return nil
        }
        guard let start = text.range(of: target + name + project)?.upperBound, let end = text[start...].firstIndex(of: "'") else {
            return name
        }
        return "\(name) (\(text[start ..< end]))"
    }

    private static func quoted(_ text: String, after marker: String) -> String? {
        guard let start = text.range(of: marker)?.upperBound, let end = text[start...].firstIndex(of: "'") else {
            return nil
        }
        return String(text[start ..< end])
    }
}
