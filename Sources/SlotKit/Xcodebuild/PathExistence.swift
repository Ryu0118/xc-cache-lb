import Synchronization

/// Remembers whether paths exist, so a line with thousands of path-like words costs a handful of lookups.
final class PathExistence: Sendable {
    private let known = Mutex<[String: Bool]>([:])
    private let check: @Sendable (String) -> Bool

    init(_ check: @escaping @Sendable (String) -> Bool) {
        self.check = check
    }

    func exists(_ path: String) -> Bool {
        if let cached = known.withLock({ $0[path] }) {
            return cached
        }
        let found = check(path)
        known.withLock { $0[path] = found }
        return found
    }
}
