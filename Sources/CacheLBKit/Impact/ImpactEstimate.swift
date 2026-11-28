/// How much of a build a candidate cannot serve, in files compiled.
package struct ImpactEstimate: Equatable, Sendable {
    /// The estimated work left, in source files; at most `total`.
    package let units: Double
    /// The work of a build with nothing reusable, in source files.
    package let total: Double
    /// Files whose content differs between the two trees.
    package let changedFiles: Int
    /// Whether a project or package manifest changed.
    package let globalChange: Bool

    package init(units: Double, total: Double, changedFiles: Int, globalChange: Bool) {
        self.units = units
        self.total = total
        self.changedFiles = changedFiles
        self.globalChange = globalChange
    }

    /// The share of a cold build the candidate leaves to do, 0 for an identical tree and 1 for no help at all.
    package var fraction: Double {
        total > 0 ? units / total : 1
    }
}
