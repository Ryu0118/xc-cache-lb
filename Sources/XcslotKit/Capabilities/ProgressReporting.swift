/// Where progress lines go while a command runs. The CLI prints them to stderr with an `xcslot:` prefix.
package protocol ProgressReporting: Sendable {
    /// Reports one line of progress.
    func note(_ line: String)
}
