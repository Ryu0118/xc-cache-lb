@testable import CacheLBKit
import Testing

@Suite("Learning the build graph from xcodebuild's log")
struct BuildLogDigestTests {
    private let log = """
    note: Target dependency graph (3 targets)
        Target 'App-product' in project 'App'
            ➜ Explicit dependency on target 'App' in project 'App'
        Target 'App' in project 'App'
            ➜ Explicit dependency on target 'Core' in project 'App'
        Target 'Core' in project 'App' (no dependencies)
    SwiftCompile normal arm64 Compiling\\ Core.swift /work/app/Sources/Core/Core.swift (in target 'Core' from project 'App')
    SwiftCompile normal arm64 /work/app/Sources/Core/Core.swift (in target 'Core' from project 'App')
    SwiftCompile normal arm64 /work/app/My\\ Folder/Main.swift (in target 'App' from project 'App')
    CompileC /dd/Obj/x.o /work/app/Legacy/x.m normal arm64 objective-c (in target 'Core' from project 'App')
    SwiftCompile normal arm64 /dd/SourcePackages/Dep.swift (in target 'Dep' from project 'Dep')
    """

    @Test("Compiled files, their targets and the dependency edges are read; other trees are ignored")
    func readsTheGraph() {
        var digest = BuildLogDigest(worktree: "/work/app")
        for line in log.split(separator: "\n") {
            digest.feed(String(line))
        }
        #expect(digest.fileTargets["Sources/Core/Core.swift"] == "Core (App)")
        #expect(digest.fileTargets["My Folder/Main.swift"] == "App (App)")
        #expect(digest.fileTargets["Legacy/x.m"] == "Core (App)")
        #expect(digest.compiled.count == 3)
        #expect(digest.dependencies["App (App)"] == ["Core (App)"])
        var knowledge = BuildKnowledge()
        knowledge.learn(digest)
        #expect(knowledge.dependents(of: "Core (App)") == ["App (App)", "App-product (App)"])
    }

    @Test("The same target name in two projects is two targets")
    func projectsKeepTargetsApart() {
        var digest = BuildLogDigest(worktree: "/work/app")
        digest.feed("SwiftCompile normal arm64 /work/app/Shared/A.swift (in target 'App' from project 'Production')")
        digest.feed("SwiftCompile normal arm64 /work/app/Shared/B.swift (in target 'App' from project 'Staging')")
        #expect(digest.fileTargets["Shared/A.swift"] == "App (Production)")
        #expect(digest.fileTargets["Shared/B.swift"] == "App (Staging)")
    }
}
