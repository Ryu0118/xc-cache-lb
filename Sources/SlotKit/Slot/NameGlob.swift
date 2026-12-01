import Foundation

/// Matches a file name against a shell glob such as `*.xcodeproj`.
enum NameGlob {
    /// Whether `name` matches `pattern`.
    static func matches(_ pattern: String, _ name: String) -> Bool {
        fnmatch(pattern, name, 0) == 0
    }
}
