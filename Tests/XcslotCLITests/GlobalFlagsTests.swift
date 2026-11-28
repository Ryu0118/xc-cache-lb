@testable import XcslotCLI
import Testing

@Suite("Flags that work anywhere on the command line")
struct GlobalFlagsTests {
    @Test("--json is taken out wherever it stands before the wrapped command's own arguments")
    func jsonAnywhere() {
        #expect(GlobalFlags.extract(["--json", "status"]) == (["status"], true))
        #expect(GlobalFlags.extract(["status", "--json"]) == (["status"], true))
        #expect(GlobalFlags.extract(["status"]) == (["status"], false))
    }

    @Test("--json after the -- separator belongs to the wrapped command")
    func jsonAfterSeparator() {
        let (words, json) = GlobalFlags.extract(["run", "--", "tool", "--json"])
        #expect(words == ["run", "--", "tool", "--json"])
        #expect(!json)
    }

    @Test("-v stands for --version only as the first word")
    func shortVersion() {
        #expect(GlobalFlags.extract(["-v"]).words == ["--version"])
        #expect(GlobalFlags.extract(["run", "--", "-v"]).words == ["run", "--", "-v"])
    }
}
