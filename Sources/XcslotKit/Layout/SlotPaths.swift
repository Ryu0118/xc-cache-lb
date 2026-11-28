/// Every path that belongs to one slot of a repository.
package struct SlotPaths: Equatable, Sendable {
    /// The slot's number, from 1.
    package let number: Int
    /// The slot's folder.
    package let directory: String
    /// The mirrored checkout; its path never changes, which is what keeps builds incremental.
    package let source: String
    /// The slot's DerivedData.
    package let derivedData: String
    /// The recorded state.
    package let state: String
    /// The lock folder.
    package let lock: String

    /// The paths of slot `number` under a repository folder.
    package init(repositoryDirectory: String, number: Int) {
        let directory = repositoryDirectory.appending(String(number))
        self.number = number
        self.directory = directory
        source = directory.appending("src")
        derivedData = directory.appending("DerivedData")
        state = directory.appending("state.json")
        lock = directory.appending("lock")
    }

    /// The folder of machine-wide build permits under the slots root.
    package static func permitsDirectory(root: String) -> String {
        root.appending("permits")
    }
}
