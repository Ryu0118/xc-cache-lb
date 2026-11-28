import Foundation
import Testing
@testable import XcslotCLI
@testable import XcslotKit

@Suite("Presenting results: JSON when piped, text in a terminal, and nothing that can rewrite a terminal")
struct OutputPresenterTests {
    private struct Sample: Encodable, Sendable {
        let name: String
    }

    @Test("piped output is a JSON envelope with ok first and the data")
    func jsonEnvelope() throws {
        let recording = RecordingOutput()
        let presenter = OutputPresenter(output: recording.output(isTerminal: false), jsonRequested: false)
        try presenter.success(CommandOutput(data: Sample(name: "x"), summary: "done", next: [NextCommand.read(.status, why: "w")]))
        #expect(recording.stdout == #"{"data":{"name":"x"},"next":[{"command":"xcslot status","why":"w"}],"ok":true,"summary":"done"}"# + "\n")
    }

    @Test("a terminal gets the summary and the next hints; --json forces JSON there too")
    func humanOutput() throws {
        let recording = RecordingOutput()
        let presenter = OutputPresenter(output: recording.output(isTerminal: true), jsonRequested: false)
        try presenter.success(CommandOutput(data: Sample(name: "x"), summary: "done", next: [NextCommand.read(.status, why: "w")]))
        #expect(recording.stdout == "done\n  next: xcslot status  (w)\n")

        let forced = RecordingOutput()
        try OutputPresenter(output: forced.output(isTerminal: true), jsonRequested: true).success(CommandOutput(data: Sample(name: "x")))
        #expect(forced.stdout.hasPrefix("{"))
    }

    @Test("escape sequences, bidi overrides and tag characters in a string are replaced, in JSON and in text")
    func sanitises() throws {
        let hostile = "a\u{1B}[31mb\u{202E}c\u{E0041}d"
        let json = RecordingOutput()
        try OutputPresenter(output: json.output(), jsonRequested: false).success(CommandOutput(data: Sample(name: hostile)))
        #expect(json.stdout.contains("a\u{FFFD}[31mb\u{FFFD}c\u{FFFD}d"))

        let text = RecordingOutput()
        OutputPresenter(output: text.output(isTerminal: true), jsonRequested: false).failure(XcslotError(.usageError, hostile))
        #expect(text.stderr.hasPrefix("xcslot: a\u{FFFD}[31mb\u{FFFD}c\u{FFFD}d [usage_error]"))
    }

    @Test("a failure always goes to stderr as { ok: false, error }, leaving stdout to the wrapped command")
    func failureOnStderr() {
        let recording = RecordingOutput()
        OutputPresenter(output: recording.output(isTerminal: false), jsonRequested: false)
            .failure(XcslotError(.slotsBusy, "busy", hint: "wait"))
        #expect(recording.stdout.isEmpty)
        #expect(recording.stderr.hasPrefix(#"{"error":{"code":"slots_busy","#))
        #expect(recording.stderr.contains(#""ok":false"#))
    }
}
