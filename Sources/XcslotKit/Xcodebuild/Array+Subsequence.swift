extension Array where Element == UInt8 {
    /// Whether `needle` occurs anywhere in the array.
    func contains(subsequence needle: [UInt8]) -> Bool {
        guard let first = needle.first, count >= needle.count else {
            return needle.isEmpty
        }
        var index = 0
        while index <= count - needle.count {
            if self[index] == first, hasSubsequence(needle, at: index) {
                return true
            }
            index += 1
        }
        return false
    }

    /// Whether `needle` starts at `index`.
    func hasSubsequence(_ needle: [UInt8], at index: Int) -> Bool {
        guard index >= 0, index + needle.count <= count else {
            return false
        }
        return needle.indices.allSatisfy { self[index + $0] == needle[$0] }
    }

    /// Whether `needle` ends right before `index`.
    func hasSubsequence(_ needle: [UInt8], endingAt index: Int) -> Bool {
        hasSubsequence(needle, at: index - needle.count)
    }
}
