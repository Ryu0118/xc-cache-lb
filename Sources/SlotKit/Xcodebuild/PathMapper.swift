/// Rewrites the slot's source paths in a command's output to the worktree's, so a diagnostic names the file the agent
/// edits. A path that exists only in the slot (a generated file) is left alone, so it still opens.
///
/// This scans bytes by hand instead of using a regular expression: the pattern needs an unbounded look-behind for an
/// ANSI style, which ICU does not support, and a line that mentions no slot path must pass through as raw bytes.
package struct PathMapper: Sendable {
    /// A path rarely holds more spaces than this; a compiler's command line holds thousands after one.
    private static let maximumEnds = 8

    private let roots: [[UInt8]]
    private let worktree: [UInt8]
    private let worktreeText: String
    private let existence: PathExistence

    /// Creates a mapper from the slot's source folder to the worktree; `exists` asks whether a worktree path exists.
    package init(slotSource: String, worktree: String, exists: @escaping @Sendable (String) -> Bool) {
        roots = PathSpellings.of(slotSource).map { Array($0.utf8) }
        self.worktree = Array(worktree.utf8)
        worktreeText = worktree
        existence = PathExistence(exists)
    }

    /// Whether a line mentions the slot at all; other lines need no mapping.
    package func mentionsSlot(_ line: [UInt8]) -> Bool {
        roots.contains { line.contains(subsequence: $0) }
    }

    /// The line with every mappable slot path rewritten to the worktree.
    package func map(_ line: [UInt8]) -> [UInt8] {
        guard mentionsSlot(line) else {
            return line
        }
        var output: [UInt8] = []
        var index = 0
        while index < line.count {
            guard let root = matchingRoot(in: line, at: index), isPathStart(line, at: index) else {
                output.append(line[index])
                index += 1
                continue
            }
            let restStart = index + root.count
            let restEnd = restEnd(in: line, from: restStart)
            output += mapped(whole: line[index ..< restEnd], rest: line[restStart ..< restEnd])
            index = restEnd
        }
        return output
    }

    private func matchingRoot(in line: [UInt8], at index: Int) -> [UInt8]? {
        roots.first { line.hasSubsequence($0, at: index) }
    }

    /// A path starts after a non-path character, an ANSI style, or `file://`.
    private func isPathStart(_ line: [UInt8], at index: Int) -> Bool {
        guard index > 0 else {
            return true
        }
        let previous = line[index - 1]
        if !Self.isPathCharacter(previous) {
            return true
        }
        return line.hasSubsequence(Array("file://".utf8), endingAt: index) || Self.endsWithAnsiStyle(line, before: index)
    }

    private static func isPathCharacter(_ byte: UInt8) -> Bool {
        (byte >= 0x30 && byte <= 0x39) || (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
            || byte == 0x5F || byte == 0x2F || byte == 0x2E || byte == 0x2D
    }

    private static func endsWithAnsiStyle(_ line: [UInt8], before index: Int) -> Bool {
        guard line[index - 1] == UInt8(ascii: "m") else {
            return false
        }
        var cursor = index - 2
        while cursor >= 0, (line[cursor] >= 0x30 && line[cursor] <= 0x39) || line[cursor] == UInt8(ascii: ";") {
            cursor -= 1
        }
        return cursor >= 1 && line[cursor] == UInt8(ascii: "[") && line[cursor - 1] == 0x1B
    }

    /// The path runs, spaces included, to a colon, a quote, a control character or the next root.
    private func restEnd(in line: [UInt8], from start: Int) -> Int {
        guard start < line.count, line[start] == UInt8(ascii: "/") else {
            return start
        }
        var cursor = start + 1
        while cursor < line.count, matchingRoot(in: line, at: cursor) == nil, !Self.stopsPath(line[cursor]) {
            cursor += 1
        }
        return cursor
    }

    private static func stopsPath(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: ":") || byte == UInt8(ascii: "'") || byte == UInt8(ascii: "\"") || byte < 0x20
    }

    private func mapped(whole: ArraySlice<UInt8>, rest: ArraySlice<UInt8>) -> [UInt8] {
        if rest.isEmpty {
            return worktree
        }
        let text = Array(rest)
        for end in candidateEnds(of: text) {
            let candidate = worktreeText + String(decoding: text[..<end], as: UTF8.self)
            if existence.exists(candidate) {
                return worktree + text
            }
        }
        return Array(whole)
    }

    /// Where a printed path can end before the line does, tried from the longest down.
    private func candidateEnds(of rest: [UInt8]) -> [Int] {
        var ends: [Int] = []
        var cursor = 1
        while cursor < rest.count, ends.count < Self.maximumEnds {
            if Self.endsPath(rest[cursor]) {
                ends.append(cursor)
            }
            cursor += 1
        }
        if ends.count < Self.maximumEnds {
            ends.append(rest.count)
        }
        return ends.reversed()
    }

    private static func endsPath(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x20, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, UInt8(ascii: ")"), UInt8(ascii: "]"), UInt8(ascii: ">"),
             UInt8(ascii: ","), UInt8(ascii: ";"): true
        default: false
        }
    }
}
