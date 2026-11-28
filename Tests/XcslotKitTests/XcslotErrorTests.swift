import Foundation
import Testing
@testable import XcslotKit

@Suite("The JSON error object agents parse from stderr")
struct XcslotErrorTests {
    @Test("an error encodes its code, retryability and next hints, and omits what is empty")
    func encodes() throws {
        let error = XcslotError(
            .slotsBusy,
            "busy",
            details: ["holders": .array([.string("slot 1")])],
            next: [NextCommand.read(.status, why: "who holds what")],
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try String(decoding: encoder.encode(error), as: UTF8.self)
        #expect(json.contains("\"code\":\"slots_busy\""))
        #expect(json.contains("\"retryable\":true"))
        #expect(json.contains("\"command\":\"xcslot status\""))
        #expect(!json.contains("hint"))
    }
}
