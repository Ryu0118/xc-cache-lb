/// What earlier builds of a repository taught about its build graph: which target each source file belongs to and
/// which targets depend on which. Estimates use it when it exists and fall back to folders when it does not.
package struct BuildKnowledge: Codable, Equatable, Sendable {
    /// The target of each file a build compiled, by path relative to the worktree.
    package var fileTargets: [String: String] = [:]
    /// Targets by the targets they depend on.
    package var dependencies: [String: [String]] = [:]

    package init() {}

    /// Takes in what a build's log showed; a file that moved to another target is taken at its latest.
    package mutating func learn(_ digest: BuildLogDigest) {
        fileTargets.merge(digest.fileTargets) { _, latest in latest }
        for (target, depended) in digest.dependencies {
            dependencies[target] = Array(Set(dependencies[target] ?? []).union(depended)).sorted()
        }
    }

    /// How many known files each target has.
    package var targetSizes: [String: Int] {
        fileTargets.values.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    /// The targets that depend on `target`, directly or not.
    package func dependents(of target: String) -> Set<String> {
        var found: Set<String> = []
        var frontier = [target]
        while let next = frontier.popLast() {
            for (candidate, depended) in dependencies where depended.contains(next) && found.insert(candidate).inserted {
                frontier.append(candidate)
            }
        }
        return found
    }
}
