/// xcslot's own options are double-dashed and come right after the command word; xcodebuild's are single-dashed.
/// Everything from the first word that is not ours goes to the wrapped command untouched, so a `--` is put in front
/// of it before the parser can read `-scheme` as a cluster of short flags.
package enum WrappedCommandSplitter {
    /// The commands whose arguments belong to the wrapped command.
    package static let defaultWrapped: Set = ["xcodebuild", "run"]
    private static let valueOptions: Set = ["--products-to", "--wait", "--slots", "--from"]

    /// `argv` with `--` inserted before the arguments of the first of `wrapped` it names.
    package static func split(_ argv: [String], wrapped: Set<String> = defaultWrapped) -> [String] {
        guard let at = argv.firstIndex(where: { !$0.hasPrefix("-") }), wrapped.contains(argv[at]) else {
            return argv
        }
        var end = at + 1
        while end < argv.count {
            let word = argv[end]
            if word == "--" {
                return argv
            }
            guard word.hasPrefix("--") else {
                break
            }
            end += valueOptions.contains(word) ? 2 : 1
        }
        return Array(argv[..<min(end, argv.count)]) + ["--"] + Array(argv[min(end, argv.count)...])
    }
}
