@testable import CacheLBKit
import Foundation
import Testing
import XcslotKit

@Suite("Where each setting comes from: environment, project, user config, default")
struct CacheLBSettingsTests {
    private let home: String
    private let configPath: String

    init() throws {
        home = NSTemporaryDirectory() + "lb-settings-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        configPath = home + "/config.json"
    }

    private func settings(_ variables: [String: String] = [:], config: String? = nil) throws -> CacheLBSettings {
        if let config {
            try config.write(toFile: configPath, atomically: true, encoding: .utf8)
        }
        let environment = HostEnvironment(
            variables: variables.merging(["XC_CACHE_LB_CONFIG": configPath]) { $1 }, currentDirectory: home, home: home, pid: 1,
        )
        return try CacheLBSettings.read(environment, fileManager: FileManager.default)
    }

    @Test("With nothing set the defaults apply")
    func defaults() throws {
        let read = try settings()
        #expect(read.slots == 3)
        #expect(read.policy() == StoragePolicy())
    }

    @Test("The user config sets the slots and the limits for every repository")
    func userConfigApplies() throws {
        let read = try settings(config: #"{"slots":2,"cacheStorage":{"maxCandidates":20,"minFreeGB":50}}"#)
        #expect(read.slots == 2)
        #expect(read.policy().maxCandidates == 20)
        #expect(read.policy().minFreeBytes == 50 << 30)
        #expect(read.policy().maxPerSlot == 4)
    }

    @Test("A repository's own limits beat the user config, key by key")
    func projectBeatsUser() throws {
        let read = try settings(config: #"{"cacheStorage":{"maxCandidates":20,"maxAgeDays":30}}"#)
        let policy = read.policy(project: CacheStorageConfig(maxCandidates: 40, minFreeGB: 200))
        #expect(policy.maxCandidates == 40)
        #expect(policy.minFreeBytes == 200 << 30)
        #expect(policy.maxAgeDays == 30)
    }

    @Test("An environment variable beats both files")
    func environmentWins() throws {
        let read = try settings(["XC_CACHE_LB_MAX_CANDIDATES": "5"], config: #"{"cacheStorage":{"maxCandidates":20}}"#)
        #expect(read.policy(project: CacheStorageConfig(maxCandidates: 40)).maxCandidates == 5)
    }

    @Test("A key that is not known, or a value out of range, is reported instead of ignored", arguments: [
        #"{"cacheStorage":{"maxCandidate":3}}"#, #"{"cacheStorage":{"maxCandidates":0}}"#, #"{"slots":99}"#, #"{"unknown":1}"#,
    ])
    func invalidConfigIsReported(config: String) {
        #expect(throws: XcslotError.self) { try settings(config: config) }
    }
}
