@testable import XcslotKit
import Synchronization

/// A git that answers from a script and remembers what it was asked.
final class FakeGit: GitRunning {
    private let calls = Mutex<[[String]]>([])
    private let answer: @Sendable ([String]) throws -> String

    init(answer: @escaping @Sendable ([String]) throws -> String = { _ in "" }) {
        self.answer = answer
    }

    var commands: [[String]] {
        calls.withLock { $0 }
    }

    func output(_ arguments: [String], in directory: String) async throws -> String {
        calls.withLock { $0.append(arguments) }
        return try answer(arguments)
    }
}
