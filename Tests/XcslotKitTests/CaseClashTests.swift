@testable import XcslotKit
import Testing

@Suite("Paths that a case-insensitive volume would merge")
struct CaseClashTests {
    @Test("a file and a folder, or two files, that differ only in case are found")
    func finds() {
        let folder = CaseClash.find(in: ["Assets/icon.png", "assets"])
        #expect(folder?.0 == "Assets" && folder?.1 == "assets")
        let files = CaseClash.find(in: ["A.swift", "a.swift"])
        #expect(files?.0 == "A.swift" && files?.1 == "a.swift")
    }

    @Test("distinct paths are not a clash")
    func none() {
        #expect(CaseClash.find(in: ["Sources/A.swift", "Sources/B.swift", "README.md"]) == nil)
    }
}
