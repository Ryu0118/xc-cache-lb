@testable import CacheLBKit
import Testing

@Suite("Estimating the work left on a project shaped like a workspace of local packages")
struct ImpactEstimatorTests {
    /// Three local packages of ten files each, plus an app target, as in `Packages/<Pkg>/Sources/<Target>/…`.
    private static let paths: [String] = {
        var paths = (1 ... 10).map { "StudyLegendsApp/Sources/App/File\($0).swift" }
        for package in ["Core", "Books", "Awards"] {
            paths += (1 ... 10).map { "Packages/\(package)/Sources/\(package)Feature/File\($0).swift" }
        }
        return paths
    }()

    private func estimator(_ knowledge: BuildKnowledge = BuildKnowledge()) -> ImpactEstimator {
        ImpactEstimator(knowledge: knowledge, sourcePaths: Self.paths)
    }

    @Test("Files of different local packages are different units, not one folder")
    func localPackagesAreSeparateUnits() {
        #expect(ImpactEstimator.folderUnit(of: "Packages/Core/Sources/CoreFeature/A.swift") == "dir:Packages/Core/Sources/CoreFeature")
        #expect(ImpactEstimator.folderUnit(of: "Packages/Books/Sources/BooksFeature/A.swift") == "dir:Packages/Books/Sources/BooksFeature")
        #expect(ImpactEstimator.folderUnit(of: "StudyLegendsApp/Sources/App/A.swift") == "dir:StudyLegendsApp/Sources/App")
        #expect(ImpactEstimator.folderUnit(of: "Scripts/tool/main.swift") == "dir:Scripts/tool")
    }

    @Test("A change in one local package costs that package's share, not every package's")
    func changeStaysInItsPackage() {
        let one = estimator().estimate(changes: ["Packages/Core/Sources/CoreFeature/File1.swift"])
        #expect(one.units == 3)
        let two = estimator().estimate(changes: ["Packages/Core/Sources/CoreFeature/File1.swift", "Packages/Books/Sources/BooksFeature/File1.swift"])
        #expect(two.units == 6)
    }

    @Test("A local package's own manifest costs less than a root manifest, and only that package's targets")
    func packageManifestIsScoped() {
        let scoped = estimator().estimate(changes: ["Packages/Core/Package.swift"])
        let root = estimator().estimate(changes: ["Package.swift"])
        #expect(scoped.units == 5)
        #expect(root.units == root.total * 0.5)
        #expect(scoped.units < root.units)
        #expect(scoped.globalChange)
    }

    @Test("Targets that depend on a changed package share the cost")
    func dependentsOfAChangedPackage() {
        var knowledge = BuildKnowledge()
        var digest = BuildLogDigest(worktree: "/w")
        for index in 1 ... 10 {
            digest.feed("SwiftCompile normal arm64 /w/Packages/Core/Sources/CoreFeature/File\(index).swift (in target 'CoreFeature' from project 'P')")
            digest.feed("SwiftCompile normal arm64 /w/StudyLegendsApp/Sources/App/File\(index).swift (in target 'App' from project 'P')")
        }
        digest.feed("Target 'App' in project 'P'")
        digest.feed("    ➜ Explicit dependency on target 'CoreFeature' in project 'P'")
        knowledge.learn(digest)
        let estimate = estimator(knowledge).estimate(changes: ["Packages/Core/Sources/CoreFeature/File1.swift"])
        #expect(estimate.units == 3 + 10 * 0.25)
    }
}
