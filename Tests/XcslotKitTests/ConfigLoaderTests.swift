@testable import XcslotKit
import Foundation
import Testing

@Suite("Reading user and project configuration strictly")
struct ConfigLoaderTests {
    private let loader = ConfigLoader(fileManager: FileManager.default)

    @Test("a missing user config means the defaults")
    func missingMeansDefaults() throws {
        let dir = try TemporaryDirectory()
        #expect(try loader.loadUser(at: dir.path.appending("config.json")) == UserConfig())
    }

    @Test("values in range are read and the rest keep their defaults")
    func readsValues() throws {
        let dir = try TemporaryDirectory()
        try dir.write(["config.json": #"{"slots":5,"waitSeconds":0,"root":"/slots"}"#])
        let config = try loader.loadUser(at: dir.path.appending("config.json"))
        #expect(config == UserConfig(slots: 5, maxConcurrent: 3, waitSeconds: 0, root: "/slots"))
    }

    @Test("an invalid config names the file in its details and points at doctor")
    func invalidNamesTheFile() throws {
        let dir = try TemporaryDirectory()
        let path = dir.path.appending("config.json")
        try dir.write(["config.json": #"{"slots":0,"colour":"red"}"#])
        let error = try #require(throws: XcslotError.self) { try loader.loadUser(at: path) }
        #expect(error.code == .stateInvalid)
        #expect(error.details == ["path": .string(path)])
        #expect(error.hint?.contains("slots") == true)
        #expect(error.hint?.contains("colour") == true)
        #expect(error.next.first?.command == "xcslot doctor")
    }

    @Test("a file that is not JSON is state_invalid, not an internal error")
    func notJSON() throws {
        let dir = try TemporaryDirectory()
        try dir.write(["config.json": "{nope"])
        let error = try #require(throws: XcslotError.self) { try loader.loadUser(at: dir.path.appending("config.json")) }
        #expect(error.code == .stateInvalid)
    }

    @Test("a project config defaults to no steps and the xcconfig include")
    func projectDefaults() throws {
        let dir = try TemporaryDirectory()
        #expect(try loader.loadProject(worktree: dir.path) == ProjectConfig())
    }

    @Test("a project config reads prepare steps and rejects an incomplete one")
    func projectSteps() throws {
        let dir = try TemporaryDirectory()
        try dir.write([".xcslot.json": #"{"prepare":[{"name":"gen","run":["tuist","generate"],"inputs":["Project.swift"],"outputs":["*.xcodeproj"]}],"sync":{"includeIgnored":[]}}"#])
        let config = try loader.loadProject(worktree: dir.path)
        #expect(config.prepare.first?.run == ["tuist", "generate"])
        #expect(config.includeIgnored.isEmpty)

        try dir.write([".xcslot.json": #"{"prepare":[{"name":"gen","run":[]}]}"#])
        let error = try #require(throws: XcslotError.self) { try loader.loadProject(worktree: dir.path) }
        #expect(error.code == .stateInvalid)
    }
}
