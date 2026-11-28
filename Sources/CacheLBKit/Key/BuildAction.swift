/// The xcodebuild action words of a command, which decide how much of a candidate's products the build can use.
package enum BuildAction {
    /// Every word xcodebuild takes as an action.
    static let words: Set = [
        "build", "build-for-testing", "test", "test-without-building", "clean", "archive", "analyze", "install",
        "installsrc", "installhdrs", "docbuild",
    ]

    /// The actions a build with the same products can serve without extra work.
    private static let compiling: Set = ["build", "build-for-testing", "test", "test-without-building"]

    /// How much of a build's work an action adds on top of `other`'s, as a fraction of the whole tree: building for
    /// tests after a plain build compiles the test targets, and an archive or an analysis starts over for them.
    package static func distance(_ wanted: Set<String>, from built: Set<String>) -> Double {
        let wanted = wanted.isEmpty ? ["build"] : wanted
        if wanted.isSubset(of: built) {
            return 0
        }
        return wanted.isSubset(of: compiling) && !built.isDisjoint(with: compiling) ? 0.05 : 0.25
    }
}
