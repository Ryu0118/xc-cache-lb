import Testing
@testable import XcslotKit

@Suite("Resolving where the config and the slots live")
struct HostEnvironmentTests {
    private func environment(_ variables: [String: String]) -> HostEnvironment {
        HostEnvironment(variables: variables, currentDirectory: "/work", home: "/Users/me", pid: 1)
    }

    @Test("the config path honours XCSLOT_CONFIG, then XDG_CONFIG_HOME, then ~/.config")
    func configPath() {
        #expect(environment(["XCSLOT_CONFIG": "/c.json"]).configPath == "/c.json")
        #expect(environment(["XDG_CONFIG_HOME": "/xdg"]).configPath == "/xdg/xcslot/config.json")
        #expect(environment([:]).configPath == "/Users/me/.config/xcslot/config.json")
    }

    @Test("the slots root honours XCSLOT_HOME, then the config, then Library/Developer/xcslot")
    func slotsRoot() {
        #expect(environment(["XCSLOT_HOME": "/h"]).slotsRoot(configured: "/cfg") == "/h")
        #expect(environment([:]).slotsRoot(configured: "/cfg") == "/cfg")
        #expect(environment([:]).slotsRoot(configured: nil) == "/Users/me/Library/Developer/xcslot")
    }

    @Test("two repositories with the same folder name get different slot folders")
    func repositoryDirectoryIsUnique() {
        let one = Repository.directory(root: "/s", main: "/a/app")
        let two = Repository.directory(root: "/s", main: "/b/app")
        #expect(one != two)
        #expect(one.hasPrefix("/s/app-"))
    }
}
