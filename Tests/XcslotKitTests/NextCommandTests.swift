@testable import XcslotKit
import Testing

@Suite("Next hints: only read-only commands, quoted so they run as printed")
struct NextCommandTests {
    @Test("a hint with a flag renders the full xcslot command line")
    func rendersFlag() {
        let hint = NextCommand.read(.slotsList, why: "why", flags: [.on("sizes")])
        #expect(hint.command == "xcslot slots list --sizes")
    }

    @Test("a flag value with a space or quote is shell-quoted")
    func quotesValue() {
        let hint = NextCommand.read(.status, why: "why", flags: [.value("from", "a b")])
        #expect(hint.command == "xcslot status --from='a b'")
        #expect(ShellQuoting.quote("it's here") == "'it'\\''s here'")
        #expect(ShellQuoting.quote("plain/path-1.2") == "plain/path-1.2")
    }
}
