import FileManagerProtocol
import Foundation
import Testing
@testable import XcslotKit

@Suite("Slot state on disk: old files still read, broken ones mean compare everything")
struct SlotStateTests {
    private let store = SlotStateStore(fileManager: FileManager.default)

    @Test("a state round-trips through the file")
    func roundTrip() throws {
        let scratch = try TemporaryDirectory()
        let path = scratch.path.appending("slot", "state.json")
        var state = SlotState()
        state.source = "/w/app"
        state.head = "abc"
        state.usedAt = 1_700_000_000_000
        state.prepared = ["gen": ["k1", "k2"]]
        state.files = ["A.swift": FileMirror(
            source: FileStamp(size: 1, mtime: 2, mode: 33188),
            destination: FileStamp(size: 1, mtime: 3, mode: 33188),
        )]
        try store.write(state, at: path)
        try store.write(state, at: path)
        #expect(store.read(at: path) == state)
    }

    @Test("a stat written before the mode was kept reads with mode -1, and a single prepare key becomes a list")
    func legacyShapes() throws {
        let scratch = try TemporaryDirectory()
        try scratch.write(["state.json": #"{"prepared":{"gen":"k"},"files":{"A":{"src":[1,2],"dst":[1,3,420]}}}"#])
        let state = store.read(at: scratch.path.appending("state.json"))
        #expect(state.prepared == ["gen": ["k"]])
        #expect(state.files["A"]?.source.mode == -1)
        #expect(state.files["A"]?.destination.mode == 420)
    }

    @Test("an unreadable state is an empty one")
    func unreadable() throws {
        let scratch = try TemporaryDirectory()
        try scratch.write(["state.json": "{broken"])
        #expect(store.read(at: scratch.path.appending("state.json")) == SlotState())
        #expect(store.read(at: scratch.path.appending("missing.json")) == SlotState())
    }

    @Test("the repository record names the main checkout")
    func repositoryRecord() throws {
        let scratch = try TemporaryDirectory()
        #expect(store.mainCheckout(of: scratch.path) == nil)
        try store.recordMainCheckout("/w/app", in: scratch.path)
        #expect(store.mainCheckout(of: scratch.path) == "/w/app")
    }
}
