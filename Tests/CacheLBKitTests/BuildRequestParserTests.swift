@testable import CacheLBKit
import Testing

@Suite("Reading what an xcodebuild command builds")
struct BuildRequestParserTests {
    private let parser = BuildRequestParser(currentDirectory: "/work/app/ios", worktree: "/work/app")

    @Test("Build-relevant options reach the key and path-like ones are relative to the worktree")
    func parsesTheKey() {
        let parsed = parser.parse(["-workspace", "App.xcworkspace", "-scheme", "App", "-configuration", "Debug", "-sdk", "iphonesimulator", "build"])
        #expect(parsed.key.container == "workspace:ios/App.xcworkspace")
        #expect(parsed.key.scheme == "App")
        #expect(parsed.key.configuration == "Debug")
        #expect(parsed.key.sdk == "iphonesimulator")
        #expect(parsed.key.directory == "ios")
        #expect(parsed.actions == ["build"])
    }

    @Test("Destination pairs in another order are one destination")
    func destinationOrderDoesNotMatter() {
        let one = parser.parse(["-destination", "platform=iOS Simulator,name=iPhone 16"])
        let two = parser.parse(["-destination", "name=iPhone 16,platform=iOS Simulator"])
        #expect(one.key == two.key)
    }

    @Test("Another simulator of the same platform and OS is the same destination")
    func deviceDoesNotMatter() {
        let byID = parser.parse(["-destination", "platform=iOS Simulator,id=0BDB60BC-4B04-431D-8B32-B2202A7C9851"])
        let otherID = parser.parse(["-destination", "id=725AD39A-FE02-4090-A3B8-7717800D5959,platform=iOS Simulator"])
        let byName = parser.parse(["-destination", "platform=iOS Simulator,name=iPhone 17 Pro"])
        #expect(byID.key == otherID.key)
        #expect(byID.key == byName.key)
        #expect(byID.key.destination == "platform=iOS Simulator")
    }

    @Test("Platform, OS and architecture still tell destinations apart")
    func platformStillMatters() {
        let simulator = parser.parse(["-destination", "platform=iOS Simulator,id=A"]).key
        #expect(parser.parse(["-destination", "platform=iOS,id=A"]).key != simulator)
        #expect(parser.parse(["-destination", "platform=iOS Simulator,OS=27.2,id=A"]).key != simulator)
        #expect(parser.parse(["-destination", "platform=macOS,arch=x86_64"]).key
            != parser.parse(["-destination", "platform=macOS,arch=arm64"]).key)
        // A key that only starts like a device key is not one
        #expect(parser.parse(["-destination", "platform=iOS Simulator,identity=A"]).key != simulator)
    }

    @Test("A missing configuration is not the same key as Debug")
    func omittedConfigurationIsItsOwnValue() {
        #expect(parser.parse(["-scheme", "App"]).key != parser.parse(["-scheme", "App", "-configuration", "Debug"]).key)
    }

    @Test("Settings and flags that change the build reach the key; output paths and verbosity do not")
    func relevantAndIrrelevantOptions() {
        let plain = parser.parse(["-scheme", "App", "build"]).key
        let noisy = parser.parse(["-scheme", "App", "-quiet", "-derivedDataPath", "/tmp/dd", "-resultBundlePath", "/tmp/r", "-only-testing:AppTests", "build"]).key
        #expect(plain == noisy)
        #expect(parser.parse(["-scheme", "App", "SWIFT_VERSION=5", "build"]).key != plain)
        #expect(parser.parse(["-scheme", "App", "-enableCodeCoverage", "YES", "build"]).key.options == ["enableCodeCoverage YES"])
    }

    @Test("Several action words are all kept", arguments: [["build-for-testing", "test"], ["clean", "build"]])
    func collectsActions(words: [String]) {
        #expect(parser.parse(["-scheme", "App"] + words).actions == Set(words))
    }

    @Test("Options that only change how tests run never make a candidate incompatible", arguments: [
        ["-only-testing", "AppTests/Login"], ["-skip-testing", "AppTests/Slow"], ["-test-iterations", "3"],
        ["-parallel-testing-enabled", "NO"], ["-parallel-testing-worker-count", "2"], ["-retry-tests-on-failure"],
        ["-test-timeouts-enabled", "YES"], ["-only-test-configuration", "English"], ["-collect-test-diagnostics", "never"],
        ["-xctestrun", "/tmp/a.xctestrun"], ["-testLanguage", "ja"],
    ])
    func optionsThatOnlyChangeTestRunsAreIrrelevant(extra: [String]) {
        #expect(parser.parse(["-scheme", "App"] + extra + ["test"]).key == parser.parse(["-scheme", "App", "test"]).key)
    }
}
