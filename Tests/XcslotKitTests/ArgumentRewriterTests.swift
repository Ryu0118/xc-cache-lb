import Testing
@testable import XcslotKit

@Suite("xcodebuild arguments: tree inputs resolve in the slot, everything else stays where the caller meant it")
struct ArgumentRewriterTests {
    private let places = ArgumentPlaces(
        currentDirectory: "/w/app/ios",
        worktree: "/w/app",
        slotSource: "/s/1/src",
        slotDerivedData: "/s/1/DerivedData",
    )

    @Test("paths are rewritten per option kind and DerivedData is the slot's")
    func rewritesPerKind() {
        let rewritten = ArgumentRewriter(places).rewrite([
            "-workspace", "App.xcworkspace",
            "-xcconfig", "/w/app/Config/Local.xcconfig",
            "-scheme", "App",
            "-resultBundlePath", "out/Test.xcresult",
            "-derivedDataPath", "build/dd",
            "-only-testing:@/w/app/ios/tests.txt",
            "SYMROOT=/w/app/build",
            "OTHER=/elsewhere/x",
            "test",
        ])
        #expect(rewritten.directory == "/s/1/src/ios")
        #expect(rewritten.derivedDataAsked == "/w/app/ios/build/dd")
        #expect(rewritten.arguments == [
            "-workspace", "App.xcworkspace",
            "-xcconfig", "/s/1/src/Config/Local.xcconfig",
            "-scheme", "App",
            "-resultBundlePath", "/w/app/ios/out/Test.xcresult",
            "-only-testing:@/s/1/src/ios/tests.txt",
            "SYMROOT=/s/1/src/build",
            "OTHER=/elsewhere/x",
            "test",
            "-derivedDataPath", "/s/1/DerivedData",
        ])
        #expect(rewritten.handOut == [ProductHandOut(built: "/s/1/src/build", destination: "/w/app/build")])
    }

    @Test("a setting built from other settings passes through, and one naming the worktree itself is not handed out")
    func settingsPassThrough() {
        let rewritten = ArgumentRewriter(places).rewrite([
            "SYMROOT=$(SRCROOT)/build", "CONFIGURATION_BUILD_DIR=/w/app", "build",
        ])
        #expect(rewritten.arguments.prefix(2) == ["SYMROOT=$(SRCROOT)/build", "CONFIGURATION_BUILD_DIR=/s/1/src"])
        #expect(rewritten.handOut.isEmpty)
    }

    @Test("only invocations that touch no project need no slot")
    func noProject() {
        #expect(XcodebuildOptions.needsNoProject(["-version"]))
        #expect(!XcodebuildOptions.needsNoProject(["-scheme", "App", "build"]))
    }
}
