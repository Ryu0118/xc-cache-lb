/// The flags that work anywhere on the command line, taken out before the parser sees it.
package enum GlobalFlags {
    /// `arguments` without `--json` (only before a `--`, after which everything is the wrapped command's) and with
    /// `-v` standing for `--version`; and whether `--json` was given.
    package static func extract(_ arguments: [String]) -> (words: [String], json: Bool) {
        let end = arguments.firstIndex(of: "--") ?? arguments.count
        let own = arguments[..<end]
        let json = own.contains("--json")
        var words = own.filter { $0 != "--json" } + arguments[end...]
        if words.first == "-v" {
            words[0] = "--version"
        }
        return (words, json)
    }
}
