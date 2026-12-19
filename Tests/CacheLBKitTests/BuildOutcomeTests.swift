@testable import CacheLBKit
import Foundation
import SlotKit
import Testing

/// The closing lines are as xcodebuild 27 printed them for StudyLegends (paths shortened).
@Suite("Whether a build that did not exit 0 left build data worth keeping")
struct BuildOutcomeTests {
    private static let testsFailed = """
    Test session results, code coverage, and logs:
    \t/dd/Logs/Test/Test-App.xcresult

    Testing failed:
    \tTest target AppTests encountered an error (Cannot test target “AppTests” on “iPhone 17 Pro”)

    ** TEST FAILED **

    Testing started
    """

    private static let onlyCodeSignFailed = """
    /dd/Build/Products/Debug-iphonesimulator/HomeTests.xctest: internal error in Code Signing subsystem
    Command CodeSign failed with a nonzero exit code

    Testing failed:
    \tCommand CodeSign failed with a nonzero exit code
    \tTesting cancelled because the build failed.

    ** TEST FAILED **


    The following build commands failed:
    \tCodeSign /dd/Build/Products/Debug-iphonesimulator/HomeTests.xctest (in target 'HomeTests-product' from project 'App')
    \tCodeSign /dd/Build/Products/Debug-iphonesimulator/BookTests.xctest (in target 'BookTests-product' from project 'App')
    \tTesting workspace App with scheme AppCI
    (3 failures)
    """

    private static let codeSignAndCompileFailed = """
    ** TEST FAILED **


    The following build commands failed:
    \tCodeSign /dd/Build/Products/Debug-iphonesimulator/HomeTests.xctest (in target 'HomeTests-product' from project 'App')
    \tSwiftCompile normal arm64 /work/app/Sources/Core/Core.swift (in target 'Core' from project 'App')
    \tTesting workspace App with scheme AppCI
    (3 failures)
    """

    private static let testBuildFailed = """
    error: error reading dependency file '/dd/Objects-normal/arm64/Widgets_dependency_info.dat': unknown opcode in dependency file
    ** TEST BUILD FAILED **


    The following build commands failed:
    \tLd /dd/Build/Products/Debug-iphonesimulator/Widgets.appex/Widgets.debug.dylib normal (in target 'Widgets' from project 'App')
    \tBuilding workspace App for testing with scheme AppCI
    (2 failures)
    """

    private static let buildFailed = """
    ** BUILD FAILED **


    The following build commands failed:
    \tSwiftCompile normal arm64 /work/app/Sources/Core/Core.swift (in target 'Core' from project 'App')
    \tBuilding workspace App with scheme App
    (2 failures)
    """

    private static let interrupted = """
    SwiftEmitModule normal arm64 Emitting\\ module\\ for\\ Core (in target 'Core' from project 'App')
    ** BUILD INTERRUPTED **
    """

    private static let testsFailedThenInterrupted = """
    ** TEST FAILED **
    ** BUILD INTERRUPTED **
    """

    private static func digest(of log: String) -> BuildLogDigest {
        var digest = BuildLogDigest(worktree: "/work/app")
        for line in log.split(separator: "\n") {
            digest.feed(String(line))
        }
        return digest
    }

    // kills: saving only on exit 0, which threw away a two-hour build whose products were fine because a test failed
    @Test("A build whose tests failed, or that only failed to code sign, is kept", arguments: [testsFailed, onlyCodeSignFailed])
    func keepsWhatBuilt(_ log: String) {
        #expect(Self.digest(of: log).leavesReusableBuild(exitCode: 65))
    }

    // kills: keeping anything that printed "TEST FAILED", including a build with a failed compile or link next to a failed code sign
    @Test("A build with any failed build command other than code signing is not kept", arguments: [codeSignAndCompileFailed, testBuildFailed, buildFailed])
    func dropsWhatFailedToBuild(_ log: String) {
        #expect(!Self.digest(of: log).leavesReusableBuild(exitCode: 65))
    }

    // kills: keeping a build that was stopped half way, by a signal or by xcodebuild itself
    @Test("A build ended by a signal or interrupted is not kept, even after its tests failed", arguments: [
        (testsFailed, Int32(128 + 9)), (testsFailed, Int32(128 + 15)), (interrupted, Int32(65)), (testsFailedThenInterrupted, Int32(65)),
    ])
    func dropsWhatWasStopped(_ log: String, _ code: Int32) {
        #expect(!Self.digest(of: log).leavesReusableBuild(exitCode: code))
    }

    // kills: treating any non-zero exit without an error banner as reusable, such as an invalid destination that fails before anything is built
    @Test("A non-zero exit without a sign that testing was reached is not kept")
    func dropsAnExitWithoutABanner() {
        let log = "xcodebuild: error: Unable to find a device matching the provided destination specifier:"
        #expect(!Self.digest(of: log).leavesReusableBuild(exitCode: 70))
        #expect(!Self.digest(of: "").leavesReusableBuild(exitCode: 65))
    }

    // kills: breaking the exit-0 rule while adding the others
    @Test("A build that exited 0 is kept whatever its log says")
    func keepsExitZero() {
        #expect(Self.digest(of: "").leavesReusableBuild(exitCode: 0))
        #expect(Self.digest(of: Self.buildFailed).leavesReusableBuild(exitCode: 0))
    }

    // kills: reading a line the pipe split across two writes as two lines, which hides the banner and the compiled file
    @Test("The tee reads a line cut across two writes as one line, and an unfinished last line too")
    func teeJoinsSplitLines() {
        let tee = BuildTee(inner: DiscardingOutput(), worktree: "/work/app")
        tee.writeStandardOutput(Data("SwiftCompile normal arm64 /work/ap".utf8))
        tee.writeStandardOutput(Data("p/Sources/Core/Core.swift (in target 'Core' from project 'App')\n** TEST ".utf8))
        tee.writeStandardError(Data("FAILED **".utf8))
        let digest = tee.digest
        #expect(digest.compiled == ["Sources/Core/Core.swift"])
        #expect(digest.fileTargets["Sources/Core/Core.swift"] == "Core (App)")
        #expect(digest.leavesReusableBuild(exitCode: 65))
    }
}

private struct DiscardingOutput: OutputWriting {
    func writeStandardOutput(_: Data) {}
    func writeStandardError(_: Data) {}
}
