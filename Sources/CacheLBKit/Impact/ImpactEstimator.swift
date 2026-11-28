/// Estimates how many source files a build has to compile when it starts from a candidate, from the files that differ.
/// Xcode decides what to rebuild; this only ranks candidates, so the constants are shape, not measurement.
package struct ImpactEstimator: Sendable {
    /// Files in the module a changed file drags along with it, per changed file.
    static let moduleFanout = 3.0
    /// The share of a dependent target recompiled when a target it imports changed.
    static let dependentShare = 0.25
    /// The share of the whole build a changed project file or package manifest puts in question.
    static let globalShare = 0.5
    /// The cost of a changed resource, in source files.
    static let resourceCost = 0.3

    private let knowledge: BuildKnowledge
    private let sizes: [String: Int]
    private let total: Double

    /// An estimator for a tree whose source files are `sourcePaths`.
    package init(knowledge: BuildKnowledge, sourcePaths: [String]) {
        self.knowledge = knowledge
        var sizes = knowledge.targetSizes
        for path in sourcePaths where knowledge.fileTargets[path] == nil {
            sizes[Self.folderUnit(of: path), default: 0] += 1
        }
        self.sizes = sizes
        total = Double(max(sourcePaths.count, 1))
    }

    /// The work left when `changes` are the files that differ.
    package func estimate(changes: [String]) -> ImpactEstimate {
        var sourceChanges: [String: Int] = [:]
        var scopes: Set<String> = []
        var resourceCost = 0.0
        var global = false
        for path in changes {
            switch InputKind.of(path) {
            case .global:
                if let scope = InputKind.packageScope(of: path) {
                    scopes.insert(scope)
                } else {
                    global = true
                }
            case .source: sourceChanges[target(of: path), default: 0] += 1
            case .resource: resourceCost += Self.resourceCost
            case .inert: break
            }
        }
        var units = resourceCost + (global ? total * Self.globalShare : 0)
        var affected = sourceChanges
        for target in scopes.flatMap(targets(under:)) where affected[target] == nil {
            units += Double(sizes[target] ?? 0) * Self.globalShare
            affected[target] = 0
        }
        var dependents: Set<String> = []
        for (target, count) in sourceChanges {
            let size = Double(sizes[target] ?? count)
            units += min(size, Double(count) * Self.moduleFanout)
        }
        for target in affected.keys {
            dependents.formUnion(knowledge.dependents(of: target))
        }
        units += dependents.subtracting(affected.keys).reduce(0) { $0 + Double(sizes[$1] ?? 0) * Self.dependentShare }
        return ImpactEstimate(units: min(units, total), total: total, changedFiles: changes.count, globalChange: global || !scopes.isEmpty)
    }

    /// The targets whose files live under `folder`: learned ones, and folder units of files nothing has taught about.
    private func targets(under folder: String) -> Set<String> {
        let learned = knowledge.fileTargets.filter { $0.key.hasPrefix(folder + "/") }.values
        let guessed = sizes.keys.filter { $0.hasPrefix("dir:" + folder + "/") || $0 == "dir:" + folder }
        return Set(learned).union(guessed)
    }

    private func target(of path: String) -> String {
        knowledge.fileTargets[path] ?? Self.folderUnit(of: path)
    }

    /// Without a learned target, a file belongs to its module-sized folder: the nearest `Sources/Name` or `Tests/Name`
    /// at any depth (a local package's targets are `Packages/Pkg/Sources/Name`), else its top two folders.
    static func folderUnit(of path: String) -> String {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count > 1 else {
            return "dir:."
        }
        let layout: Set = ["Sources", "Source", "Tests", "Modules"]
        if let at = parts.dropLast(2).firstIndex(where: layout.contains) {
            return "dir:" + parts[...(at + 1)].joined(separator: "/")
        }
        return "dir:" + parts.prefix(parts.count > 2 ? 2 : 1).joined(separator: "/")
    }
}
