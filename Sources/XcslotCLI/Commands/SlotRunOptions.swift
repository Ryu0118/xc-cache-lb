import ArgumentParser
import XcslotKit

/// The options `xcodebuild` and `run` share, and the invocation both turn into.
struct SlotRunOptions: ParsableArguments {
    @Flag(name: .customLong("no-dsym"), help: "Hand products out without debug symbols (faster, but a debugger may show wrong lines later).")
    var noDsym = false

    @Flag(name: .customLong("no-wait"), help: "Fail at once with slots_busy when no slot is free.")
    var noWait = false
    @Option(name: .customLong("products-to"), help: ArgumentHelp(
        "Clone the built products here, with debug symbols; they outlive the slot's next build.", valueName: "dir",
    ))
    var productsTo: String?

    @Option(name: .customLong("wait"), help: ArgumentHelp(
        "How long to wait for a free slot (default: the config's waitSeconds).", valueName: "seconds",
    ))
    var wait: Int?

    @Option(name: .customLong("slots"), help: ArgumentHelp(
        "Use up to this many slots for this run, and let as many builds run at once; extra slots are removed after a day unused.",
        valueName: "count",
    ))
    var slots: Int?

    @Option(name: .customLong("from"), help: ArgumentHelp("The worktree to build, instead of the current directory.", valueName: "dir"))
    var from: String?

    /// Rejects values that are not whole numbers from zero up.
    func validate() throws {
        for (name, value) in [("--wait", wait), ("--slots", slots)] where (value ?? 0) < 0 {
            throw ValidationError("\(name) takes a whole number, got \(value ?? 0)")
        }
    }

    /// The request these options and `arguments` describe.
    func request(wrapped: SlotRunRequest.Wrapped, arguments: [String]) -> SlotRunRequest {
        let waiting: SlotRunRequest.Wait? = noWait ? SlotRunRequest.Wait.never : wait.map { .seconds($0) }
        return SlotRunRequest(
            wrapped: wrapped, arguments: arguments, from: from, wait: waiting,
            slots: slots.map { max(1, $0) }, productsTo: productsTo, dsym: !noDsym,
        )
    }
}
