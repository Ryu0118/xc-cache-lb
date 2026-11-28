# Swift Coding Rules

Language-level conventions for xcslot. Architecture, layering, Runners, dependency injection, and the SSoT / DRY /
SOLID principles live in `coding-rules.md`; lint-enforced details in `lint-and-format.md`.

## Files and directories

- One concern per file; extensions go in `Type+Concern.swift`.
- Group 2-3 or more related files per subdirectory. Do not create a directory for a single file, and do not turn the
  module root into nothing but directories.
- SwiftPM discovers sources recursively, so moving files between subdirectories needs no `Package.swift` change. Do
  pure moves with `git mv` in their own behavior-neutral commit.

## Access Control

- Use `package` for any declaration that another module in this package (the executable target, the CLI target, the
  test targets) needs. Do not use `public` unless the symbol is part of a library product consumed outside this
  package.
- Default to `internal` (no modifier) inside a module, and `private` / `fileprivate` for implementation details.
- Widening access (`private` → `internal` / `package`) to allow a file split is fine, as long as no `public`
  signature changes.
- Tests reach `internal` symbols through `@testable import`; do not widen access just for tests.
- Keep stored protocol dependencies as `any Protocol`; use `some Protocol` for initializer parameters when the
  concrete type need not escape.

## Type selection and shared context

- Use an `enum` as a namespace only when its operations are stateless, pure helpers or process-wide format
  constants. Do not use an enum to hide a reusable configuration, dependency, resource, or invariant.
- Use a `struct` when several operations share immutable configuration or a dependency. Capture that context once,
  and precompute non-trivial derived values when doing so prevents repeated work or prevents callers from mixing
  values from different domains (a slot's paths, a repository's layout).
- Use an `actor` only when mutable state is shared across concurrent tasks and its mutations must be serialized. A
  shared instance alone is not a reason to use an actor; pure helpers and immutable context remain synchronous
  structs.
- Keep finite outcomes, modes, scopes, and error classifications as enums. Keep per-call parser or algorithm state
  local to a struct or function rather than turning a stateless helper into an actor.
- Do not create a catch-all service or split a pure helper without a concrete shared context.

## Comments and Documentation

- Comment the "why", not the "what". Add a comment only where a future agent could misread the intent or make the
  wrong change from the code alone: a non-obvious invariant, an external spec (a file format, a CLI contract, an OS
  quirk), failure, fallback, cancellation, or ownership. Do not comment self-explanatory code.
- Use `//` for a local, non-obvious reason or invariant; use `///` for a package/public API contract: behavior,
  inputs, outputs, errors, isolation, or lifetime.
- Every `package` or `public` declaration in `XcslotKit` and `XcslotCLI` needs a `///` doc comment (enforced by the
  `missing-docs` AST lint rule). Initializers, `CodingKeys`, `errorDescription`, `==`, and result-builder /
  string-interpolation hooks are exempt.
- Use DocC for concepts that span several symbols or workflow steps (slot lifecycle, sync and write-back). Keep a
  module overview in `<Module>.docc/<Module>.md`; add topic articles only when a symbol comment is insufficient.
- Treat `try?`, `@unchecked Sendable`, fallback branches, and cleanup races as review hotspots: add a concise
  rationale when the safety or ownership decision is not obvious from the code.
- Update or remove an explanation when the behavior changes or becomes self-evident.

## Abstraction

- Do not extract abstractions from code that only looks similar. Before factoring out a shared helper, check what is
  actually identical across call sites. If the guard condition, the non-shared branch, and the return shape all
  differ, leave the near-duplicates alone; only extract when the shared part is substantial.
- Free functions are not allowed at file scope (`no-top-level-function`). Put helpers on a type, in an extension, or
  in a caseless namespace `enum`.

## Concurrency

- The package builds in Swift 6 language mode with complete strict concurrency checking. Code must compile with no
  data-race diagnostics.
- Do not use `@unchecked Sendable` to silence the compiler; fix the isolation. If it is genuinely required (for
  example wrapping a non-Sendable system handle), keep it minimal and add a `//` rationale.
- Use `Mutex` (Synchronization) for small locked state that does not warrant an actor.
- Shared mutable state goes in an `actor`. Value types and immutable classes conform to `Sendable` normally.
- Protocols whose conformers cross concurrency domains are declared `Sendable`.

## Errors

- See `coding-rules.md` (`XcslotError` with a closed `ErrorCode`; never swallowed).

## Testing

- Use Swift Testing only (`import Testing`, `@Test`, `@Suite`, `#expect`, `#require`). Do not use XCTest.
- Import the module under test with `@testable import XcslotKit` (or `XcslotCLI` in `XcslotCLITests`).
- Test functions use lowerCamelCase names, never a `test` prefix, underscores, or backtick phrases. Put the
  human-readable sentence in `@Test("…")`, and make it add information beyond the function name. `@Suite`
  descriptions must describe behavior, not repeat the type name.
- Unit tests never touch the real network or depend on the developer's home directory. Inject fakes, and use a
  temporary directory for file-system tests. Tests that need real external tools belong in integration / contract
  tests (see `coding-rules.md`).
- Parameterize with `@Test(arguments:)` instead of copy-pasted tests.
- All identifiers, comments, test names, and diagnostics are in English.
- Put test fixture files under a `Fixtures/` directory; the AST linter skips it.
