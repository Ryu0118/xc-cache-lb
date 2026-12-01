/// A command a failure or result suggests running next. It always runs as printed.
package struct NextCommand: Equatable, Sendable, Codable {
    /// The full command line, starting with `xcslot`.
    package let command: String
    /// Why running it helps.
    package let why: String

    /// Builds a hint for a read-only command, quoting flag values for a POSIX shell.
    package static func read(_ path: ReadOnlyCommand, why: String, flags: [Flag] = []) -> NextCommand {
        let words = ["xcslot"] + path.rawValue.split(separator: " ").map(String.init) + flags.map(\.rendered)
        return NextCommand(command: words.joined(separator: " "), why: why)
    }

    /// A flag on a hinted command.
    package enum Flag: Sendable {
        case on(String)
        case value(String, String)

        fileprivate var rendered: String {
            switch self {
            case let .on(name): "--\(name)"
            case let .value(name, value): "--\(name)=\(ShellQuoting.quote(value))"
            }
        }
    }
}
