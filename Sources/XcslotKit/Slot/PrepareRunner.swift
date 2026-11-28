import FileManagerProtocol
import Foundation

/// Runs each prepare step whose inputs changed since it last ran in this slot.
package struct PrepareRunner: Sendable {
    /// Runs one step's command and returns its exit status.
    package typealias Execute = @Sendable (_ argv: [String], _ directory: String) async throws -> Int32

    private let fileManager: any FileManagerProtocol
    private let reporter: any ProgressReporting

    /// Creates a runner that reports each step it starts.
    package init(fileManager: some FileManagerProtocol, reporter: some ProgressReporting) {
        self.fileManager = fileManager
        self.reporter = reporter
    }

    /// Runs the steps in order and returns the names of those that ran.
    package func run(_ steps: [PrepareStep], state: inout SlotState, execute: Execute) async throws -> [String] {
        let keys = PrepareKey(fileManager: fileManager)
        let generated = GeneratedFiles(fileManager: fileManager)
        var ran: [String] = []
        for step in steps {
            let before = try generated.find(in: step.directory, outputs: step.outputs)
            let present = (step.outputs.isEmpty || !before.isEmpty) && step.requires.allSatisfy { fileManager.fileExists(atPath: $0) }
            let given = keys.key(for: step)
            // A step after one that just ran runs too: what it reads may be what that step produced.
            if ran.isEmpty, state.prepared[step.name]?.contains(given) == true, present {
                continue
            }
            let snapshot = try snapshot(of: before)
            reporter.note(step.name)
            let code = try await execute(step.argv, step.directory)
            guard code == 0 else {
                throw XcslotError(
                    .prepareFailed,
                    "\(step.name) exited \(code)",
                    hint: "The step's own output is above; it ran as: \(step.argv.joined(separator: " "))",
                    details: ["step": .string(step.name), "exitCode": .int(Int(code))]
                )
            }
            let kept = try restoreMtimes(snapshot)
            if !snapshot.isEmpty {
                reporter.note("\(step.name) left \(kept) of \(snapshot.count) generated files unchanged")
            }
            // A step may rewrite its own inputs, as a resolver does with its lock file. Both versions count as done,
            // so a worktree that still holds the earlier lock file does not run the step again.
            let left = keys.key(for: step)
            state.prepared[step.name] = left == given ? [given] : [given, left]
            ran.append(step.name)
        }
        return ran
    }

    private struct Snapshot {
        let mtime: Date
        let hash: String
    }

    private func snapshot(of paths: [String]) throws -> [String: Snapshot] {
        var snapshot: [String: Snapshot] = [:]
        let reader = FileEntryReader(fileManager: fileManager)
        for path in paths {
            guard let entry = try reader.entry(at: path), let content = fileManager.contents(atPath: path) else {
                continue
            }
            snapshot[path] = Snapshot(mtime: Date(timeIntervalSince1970: entry.mtime / 1000), hash: FileDigest.hex(content))
        }
        return snapshot
    }

    /// Gives files a generator rewrote with identical content their old mtime back.
    private func restoreMtimes(_ snapshot: [String: Snapshot]) throws -> Int {
        var kept = 0
        for (path, old) in snapshot {
            guard let content = fileManager.contents(atPath: path), FileDigest.hex(content) == old.hash else {
                continue
            }
            try fileManager.setAttributes([.modificationDate: old.mtime], ofItemAtPath: path)
            kept += 1
        }
        return kept
    }
}
