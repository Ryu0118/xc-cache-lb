import ArgumentParser
import XcslotKit

/// The options `xcodebuild` and `plan` share, and the request they turn into.
struct BuildOptions: ParsableArguments {
    @Flag(name: .customLong("no-dsym"), help: "Hand products out without debug symbols (faster, but a debugger may show wrong lines later).")
    var noDsym = false

    @Flag(name: .customLong("no-wait"), help: "Fail at once with slots_busy when no slot is free.")
    var noWait = false

    @Option(name: .customLong("products-to"), help: ArgumentHelp(
        "Clone the built products here, with debug symbols; they outlive the slot's next build.", valueName: "dir",
    ))
    var productsTo: String?

    @Option(name: .customLong("wait"), help: ArgumentHelp(
        "How long to wait for a free slot (default: XC_CACHE_LB_WAIT, else 3600).", valueName: "seconds",
    ))
    var wait: Int?

    @Option(name: .customLong("slots"), help: ArgumentHelp(
        "Use this many slots for this run: that many builds run at once (default: XC_CACHE_LB_SLOTS, else 3).", valueName: "count",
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
    func request(arguments: [String]) -> SlotRunRequest {
        let waiting: SlotRunRequest.Wait? = noWait ? SlotRunRequest.Wait.never : wait.map { .seconds($0) }
        return SlotRunRequest(
            wrapped: .xcodebuild, arguments: arguments, from: from, wait: waiting,
            slots: slots.map { max(1, $0) }, productsTo: productsTo, dsym: !noDsym,
        )
    }
}
