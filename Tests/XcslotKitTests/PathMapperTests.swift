import Foundation
import Synchronization
import Testing
@testable import XcslotKit

@Suite("Output paths point at the worktree, except for files that exist only in the slot")
struct PathMapperTests {
    private func mapper(
        slot: String = "/s/1/src",
        existing: @escaping @Sendable (String) -> Bool = { _ in true },
    ) -> PathMapper {
        PathMapper(slotSource: slot, worktree: "/w/app", exists: existing)
    }

    private func map(_ mapper: PathMapper, _ line: String) -> String {
        String(decoding: mapper.map(Array(line.utf8)), as: UTF8.self)
    }

    @Test("a slot path becomes the worktree's, a generated file stays, and unrelated paths are untouched")
    func basics() {
        let mapper = mapper { $0 != "/w/app/Derived/Gen.swift" }
        #expect(map(mapper, "/s/1/src/A.swift:3:5: error: boom") == "/w/app/A.swift:3:5: error: boom")
        #expect(map(mapper, "/s/1/src/Derived/Gen.swift:1:1: warning: x") == "/s/1/src/Derived/Gen.swift:1:1: warning: x")
        #expect(map(mapper, "cd /s/1/src") == "cd /w/app")
        #expect(map(mapper, "/s/1/DerivedData/Build stays") == "/s/1/DerivedData/Build stays")
    }

    @Test("both spellings of a /private path map, so debug info and diagnostics agree")
    func privateSpellings() {
        let mapper = mapper(slot: "/private/var/x/src")
        #expect(map(mapper, "/var/x/src/A.swift:1:1: error: e") == "/w/app/A.swift:1:1: error: e")
        #expect(map(mapper, "cd /private/var/x/src/Sub") == "cd /w/app/Sub")
    }

    @Test("a path with spaces, ANSI styling, file:// and surrounding punctuation maps")
    func realisticLines() {
        let present: Set = ["/w/app/My App/View.swift", "/w/app/A.swift", "/w/app/B.swift"]
        let mapper = mapper { present.contains($0) }
        #expect(map(mapper, "/s/1/src/My App/View.swift:3:1: error: e") == "/w/app/My App/View.swift:3:1: error: e")
        #expect(map(mapper, "\u{1B}[1m/s/1/src/A.swift:1:1: \u{1B}[0m") == "\u{1B}[1m/w/app/A.swift:1:1: \u{1B}[0m")
        #expect(map(mapper, "open file:///s/1/src/A.swift") == "open file:///w/app/A.swift")
        #expect(map(mapper, "(/s/1/src/A.swift) and /s/1/src/B.swift here") == "(/w/app/A.swift) and /w/app/B.swift here")
        #expect(map(mapper, "/s/1/src/Gen Only.swift:1: e") == "/s/1/src/Gen Only.swift:1: e")
    }

    @Test("a compiler command line with thousands of words costs a handful of existence checks")
    func boundedLookups() {
        let looks = Mutex(0)
        let mapper = mapper { path in
            looks.withLock { $0 += 1 }
            return path == "/w/app/X.swift"
        }
        let flags = (0 ..< 3000).map { "-Xflag\($0) /elsewhere/p\($0)" }.joined(separator: " ")
        let mapped = map(mapper, "swift-frontend -primary-file /s/1/src/X.swift \(flags)")
        #expect(mapped.hasPrefix("swift-frontend -primary-file /w/app/X.swift -Xflag0"))
        #expect(looks.withLock { $0 } < 10)
    }

    @Test("a stream split in the middle of a path is still rewritten, and a last line without a newline is delivered")
    func forwarderSplitsLines() {
        let written = Mutex(Data())
        let forwarder = LineForwarder(mapper: mapper()) { chunk in written.withLock { $0.append(chunk) } }
        for chunk in ["one /s/1/s", "rc/A.swift:1\ntwo", " end"] {
            forwarder.feed(Data(chunk.utf8))
        }
        forwarder.finish()
        #expect(String(decoding: written.withLock { $0 }, as: UTF8.self) == "one /w/app/A.swift:1\ntwo end")
    }

    @Test("bytes that are not UTF-8 pass through unchanged when the line mentions no slot")
    func binaryPassesThrough() {
        let written = Mutex(Data())
        let forwarder = LineForwarder(mapper: mapper()) { chunk in written.withLock { $0.append(chunk) } }
        let binary = Data([0xFF, 0xFE, 0x00, 0x0A, 0x80, 0xC3])
        forwarder.feed(binary)
        forwarder.finish()
        #expect(written.withLock { $0 } == binary)
    }
}
