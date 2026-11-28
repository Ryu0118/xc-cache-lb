# Coding Rules

Design rules for this package. Language-level conventions live in `swift-coding.md`; lint-enforced details in
`lint-and-format.md`. Where a rule here collides with a product invariant in `CLAUDE.md`, the invariant wins and
the exception is recorded there.

## Principles

- **SSoT (single source of truth).** Every fact has exactly one owner: a config key, an environment variable name, a
  default value, a CLI contract, an output format, an exit code. Everything else derives from it. When a fact must be
  duplicated across a boundary you do not control (xcodebuild's option names, git's output format, the skill text),
  add a drift test that fails when the two disagree.
- **DRY, but not prematurely.** Deduplicate knowledge (rules, constants, decisions), not code that merely looks alike.
  Extract a shared helper only when the guard, the branches, and the result semantics are the same; otherwise leave
  the near-duplicates.
- **SOLID**, as practiced here:
  - *Single responsibility*: one use case per Runner, one concern per file, one type per file. A loader only locates,
    reads, and decodes; validation, defaulting, and construction are separate steps.
  - *Open/closed*: add a capability by adding a type that conforms to an existing protocol, not by growing `switch`es
    across the codebase.
  - *Liskov*: a fake or alternative implementation must honour the protocol's documented contract (errors, ordering,
    cancellation), so tests exercise real behaviour.
  - *Interface segregation*: small, focused capability protocols (`-ing` names) instead of one catch-all service.
  - *Dependency inversion*: the Kit declares the protocols it needs; the composition root (CLI / executable) supplies
    the live implementations.
- **YAGNI.** Do not add options, layers, or protocols without a caller that needs them now.

## Targets and layers

```text
Sources/xcslot/       @main composition root only
Sources/XcslotCLI/    ArgumentParser commands, presenters, and the live context that wires everything together
Sources/XcslotKit/    Runners, capability protocols with their live adapters, and every rule of the product
```

- `Sources/xcslot/` contains `@main` and nothing else: it hands control to the CLI target. No `ParsableCommand`s here.
- `Sources/XcslotCLI/` (library) holds the ArgumentParser commands, the output presenters, the standard streams, and
  the live `CLIContext`, the one place that reads `ProcessInfo` and wires the Kit's live adapters together. It has its
  own `XcslotCLITests` target.
  CLI commands may translate parsed arguments into Kit requests, call one injected Runner, and present its result;
  they must not implement or sequence use-case logic.
- `Sources/XcslotKit/` holds all use-case logic and workflow sequencing in Runners, the capability protocols they
  depend on, and the live adapters of those protocols (`Git`, `SubprocessToolRunner`, `SubprocessChildRunner`,
  `SysctlProcessTable`, `SystemClock`), built on ProcessRunning and FileManagerProtocol. It never parses `argv`, calls
  `exit`, prints, or reads `ProcessInfo` / `FileManager.default` inside methods.
- Dependencies point one way: `xcslot -> XcslotCLI -> XcslotKit`. The Kit never imports ArgumentParser.
- `Sources/xc-cache-lb/ -> CacheLBCLI -> CacheLBKit -> XcslotKit` follows the same rules for the second executable.
  `CacheLBKit` builds on XcslotKit's `package` pieces (the slot session, locks, the mirror) instead of copying them.
- Add a lower-level module (for example a `Core`) only when something other than the Kit needs its types.

## Commands are thin; Runners own the use case

- A command does only: parse and validate CLI syntax → build a Kit input (`<UseCase>Request` or plain values) → call
  **one injected** Kit Runner → present its outcome and map it to an exit status. Branching policy, defaults,
  thresholds, error classification, and slot mutation belong in the Kit.
- Do not orchestrate use-case steps in a CLI command. Taking a slot, syncing, preparing, running, writing back and
  handing out products is one sequence, and it belongs in `SlotRunner`.
- One `package struct <UseCase>Runner: Sendable` per use case.
  - Stored dependencies are `private let x: any P`; the initializer takes `some P`. The composition root supplies the
    live implementations, bundled in `SlotDependencies`, so a test swaps any one of them.
  - `func run(...) async throws -> <Outcome>` returns a value. The Runner does not print. Progress that must stream
    is reported through an injected reporter protocol.
  - Finite outcomes, modes, and error classes are `enum`s.
- Frontends other than the CLI (JSON, tests) call the same Runner; they may encode results but never duplicate
  use-case logic.

## Side effects behind protocols

- **Processes**: use `swiftlang/swift-subprocess` through `Ryu0118/ProcessRunning` (`ProcessRunning` /
  `ProcessRunner`), or a small domain protocol on top of it (`GitRunning`, `ToolRunning`, `ChildProcessRunning`).
  Never use `Foundation.Process`.
- **File system**: use `Ryu0118/FileManagerProtocol` (`any FileManagerProtocol`, default `FileManager.default`).
  Kit code never calls `FileManager.default`, `Data(contentsOf:)`, or `.write(to:)` directly.
- **Environment and home directory**: read `ProcessInfo` in one place (the composition root) and pass values in
  through `Environment`. Never read environment variables deep inside the Kit.
- **Clock and waiting**: behind `Clocking`. A test never sleeps for real.
- **Output**: go through an injectable output type (closures for stdout / stderr with a `live` value), not bare
  `print` / `FileHandle`. Data goes to stdout; progress and diagnostics go to stderr.
- Name capability protocols with `-ing` / `-able` (`GitRunning`, `Clocking`); name live implementations `Live*` /
  `Posix*` / `Subprocess*` when the name would otherwise be ambiguous.
- Injection is by initializer only. No global mutable state, no service locators, no `@Dependency`.

## Errors and exit codes

- A failure the caller can cause or fix is a thrown `XcslotError` (`Error, Equatable, Sendable,
  CustomStringConvertible`) carrying a closed `ErrorCode` enum, a message that says what went wrong, and a hint that
  says how to fix it. A thrown error of any other type is a bug and surfaces as `internal_error`.
- Never swallow an error after printing it: rethrow or map it to an exit status.
- Exit statuses are defined once, on `ErrorCode`. A wrapped child process's status passes through unchanged, which
  is why xcslot's own codes sit at 100 and above (project exception to the usual 64/78 convention).

## Tests

- Kit Runners are tested with fakes (`Fake*`, `Recording*`, `Failing*`, `Stub*`) injected through the initializer;
  CLI commands are tested through the CLI test target with a recording output.
- Unit tests do not use the network, the developer's home directory, or real `xcodebuild`; file-system tests use a
  temporary directory.
- Anything that needs a real external tool is an integration or contract test in its own clearly named target or
  package, never mixed into a unit target: real git, real files and real child processes in
  `XcslotKitIntegrationTests` and `XcslotCLIIntegrationTests` (these run with `swift test`, they are fast and need
  nothing but git), real `xcodebuild` only in `E2ETestsPackage` (run by `mise run e2e`).
