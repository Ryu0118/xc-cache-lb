import Foundation
import Testing
@testable import XcslotKit
import XcslotTestSupport

@Suite("Handing built products out of the slot")
struct ProductsHandOutTests {
    private let machO = Data([0xCF, 0xFA, 0xED, 0xFE, 0, 0, 0, 0])

    @Test("the binaries that get dSYMs include plain ones at the folder's root and in nested bundles")
    func debuggableBinaries() throws {
        let scratch = try Scratch()
        let products = scratch.path.appending("products")
        for path in ["tool", "Debug/lib.dylib", "App.app/App", "App.app/PlugIns/Ext.appex/Ext"] {
            try scratch.write(products, [path: ""])
            try machO.write(to: URL(filePath: products.appending(path)))
        }
        try scratch.write(products, ["readme": "text", "App.app/Info.plist": "plist"])
        let found = try DebuggableBinaries(fileManager: FileManager.default).find(in: products)
            .map { String($0.dropFirst(products.count + 1)) }.sorted()
        #expect(found == ["App.app/App", "App.app/PlugIns/Ext.appex/Ext", "Debug/lib.dylib", "tool"])
    }

    @Test("a dSYM sits beside the outermost bundle that holds the binary, never inside it")
    func dsymPlacement() {
        let embedder = DebugSymbolEmbedder(fileManager: FileManager.default, tools: FailingTools())
        #expect(embedder.dsym(for: "/p/Debug/App.app/PlugIns/Ext.appex/Ext", in: "/p/Debug") == "/p/Debug/App.app.dSYM")
        #expect(embedder.dsym(for: "/p/Debug/tool", in: "/p/Debug") == "/p/Debug/tool.dSYM")
    }

    @Test("a products folder must be new, empty or one xcslot made")
    func destinationCheck() throws {
        let scratch = try Scratch()
        let handOut = ProductsHandOut(fileManager: FileManager.default, tools: scratch.tools)
        try scratch.write(scratch.path, ["taken/mine.txt": "keep", "ours/.xcslot-products": ""])
        try FileManager.default.createDirectory(atPath: scratch.path.appending("empty"), withIntermediateDirectories: true)
        try handOut.checkDestination(scratch.path.appending("empty"))
        try handOut.checkDestination(scratch.path.appending("missing"))
        try handOut.checkDestination(scratch.path.appending("ours"))
        let error = #expect(throws: XcslotError.self) { try handOut.checkDestination(scratch.path.appending("taken")) }
        #expect(error?.code == .usageError)
    }

    @Test("merging replaces each product whole, leaves unrelated files, and skips what the caller changed")
    func merge() async throws {
        let scratch = try Scratch()
        let source = scratch.path.appending("built")
        let destination = scratch.path.appending("out")
        try scratch.write(source, ["Debug/App.app/Info.plist": "plist", "Debug/App": "built"])
        try scratch.write(destination, ["Debug/App.app/Resource": "old", "Debug/Notes.txt": "mine", "Debug/App": "caller"])
        let handOut = ProductsHandOut(fileManager: FileManager.default, tools: scratch.tools)

        let cloned = try await handOut.merge(from: source, to: destination) { $0 == destination.appending("Debug/App") }
        #expect(cloned == 1)
        #expect(scratch.read(destination, "Debug/App.app/Info.plist") == "plist")
        #expect(!FileManager.default.fileExists(atPath: destination.appending("Debug/App.app/Resource")))
        #expect(scratch.read(destination, "Debug/Notes.txt") == "mine")
        #expect(scratch.read(destination, "Debug/App") == "caller")
    }

    @Test("cloning replaces the folder whole and marks it as xcslot's")
    func cloneAll() async throws {
        let scratch = try Scratch()
        let derivedData = scratch.path.appending("dd")
        try scratch.write(derivedData, ["Build/Products/Debug/App": "built"])
        let destination = scratch.path.appending("deep", "out")
        let handOut = ProductsHandOut(fileManager: FileManager.default, tools: scratch.tools)
        #expect(try await handOut.cloneAll(derivedData: derivedData, to: destination))
        #expect(scratch.read(destination, "Debug/App") == "built")
        #expect(FileManager.default.fileExists(atPath: destination.appending(".xcslot-products")))
        #expect(try await handOut.cloneAll(derivedData: scratch.path.appending("nothing"), to: destination) == false)
    }
}

private struct FailingTools: ToolRunning {
    func run(_ argv: [String], in directory: String?) async throws -> ToolResult {
        throw XcslotError(.internalError, "unexpected tool call")
    }
}
