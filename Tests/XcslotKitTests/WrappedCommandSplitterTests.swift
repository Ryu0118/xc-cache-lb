import Testing
@testable import XcslotKit

@Suite("Splitting xcslot's options from the wrapped command's")
struct WrappedCommandSplitterTests {
    @Test("own options stay with xcslot and everything after them reaches the wrapped command untouched")
    func splits() {
        #expect(WrappedCommandSplitter.split(["xcodebuild", "--products-to", "out", "--no-wait", "-scheme", "App", "build"])
            == ["xcodebuild", "--products-to", "out", "--no-wait", "--", "-scheme", "App", "build"])
        #expect(WrappedCommandSplitter.split(["run", "--", "swift", "build"]) == ["run", "--", "swift", "build"])
        #expect(WrappedCommandSplitter.split(["run", "swift", "build", "--verbose"]) == ["run", "--", "swift", "build", "--verbose"])
        #expect(WrappedCommandSplitter.split(["--json", "status"]) == ["--json", "status"])
    }

    @Test("a wrapped command with no arguments gets an empty tail")
    func noArguments() {
        #expect(WrappedCommandSplitter.split(["run"]) == ["run", "--"])
        #expect(WrappedCommandSplitter.split([]) == [])
    }
}
