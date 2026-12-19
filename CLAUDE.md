# xcslot

`xcslot` is a prefix for build commands: `xcslot xcodebuild …` mirrors the caller's git worktree into a slot at a
fixed path and runs the command there, so Xcode's build data stays warm across worktrees. Its users are mostly coding
agents. [README.md](README.md) is the product description (`xc-cache-lb`; `xcslot` is in [docs/xcslot.md](docs/xcslot.md)) and [docs/](docs) the reference; this file is what you need
to change the code. `AGENTS.md` is a symlink to this file. Update `CLAUDE.md`, never the symlink.

It is a Swift package (Swift 6.2, macOS 15+) built on `swift-argument-parser`, `Ryu0118/ProcessRunning`
(swift-subprocess) and `Ryu0118/FileManagerProtocol`.

## Commands

| Command                    | Purpose                                                                                       |
| -------------------------- | --------------------------------------------------------------------------------------------- |
| `mise run setup`           | Install the pinned tools, wire the git hooks, format, and initialise docsync.                 |
| `swift build`              | Build the package.                                                                            |
| `swift test`               | Unit and integration tests (real git and real child processes, no `xcodebuild`).              |
| `mise run e2e`             | Real `xcodebuild` on a generated Swift package through the built binary; macOS, ~10 s warm.   |
| `mise run check`           | SwiftFormat, SwiftLint, my-swift-linter, build, test and docsync in one go.                   |
| `mise run lint`            | SwiftLint `--strict`.                                                                         |
| `mise run ast-lint`        | my-swift-linter (`mise run ast-fix` applies its autofixes).                                   |
| `mise run docs`            | Regenerate the output tables in `docs/reference.md` after changing a report type.             |
| `mise run release-build`   | The two standalone macOS binaries in `dist/`.                                                 |
| `swift run xcslot -- …`    | The CLI from source.                                                                          |
| `scripts/art.sh`           | Re-render the README header, chart and chips from `scripts/art/*.html` (Chrome and Apple's bezel). |

## Architecture

```text
Sources/xcslot/       @main composition root only
Sources/SlotCLI/    ArgumentParser commands, output presenters, the live CLIContext, the embedded agent skill
Sources/SlotKit/    Runners (one per use case), capability protocols with their live adapters, and every rule
Sources/xc-cache-lb/  @main of the second executable, xc-cache-lb (see "xc-cache-lb" below)
Sources/CacheLBCLI/   xc-cache-lb's commands and live context
Sources/CacheLBKit/   xc-cache-lb's rules: build key, input manifest, impact estimate, candidate selection and store
Tests/SlotKitTests/              fakes, no real processes
Tests/SlotKitIntegrationTests/   real git, real files, real child processes
Tests/SlotCLITests/              commands against a fake context
Tests/SlotCLIIntegrationTests/   the whole CLI in-process against real git and real processes
Tests/CacheLBKitTests/            xc-cache-lb's rules against fakes
Tests/CacheLBIntegrationTests/    xc-cache-lb against real git, real clones and real child processes
Tests/SlotTestSupport/           fakes and the real-git scratch helpers the test targets share
E2ETestsPackage/                   the built binary against real xcodebuild (separate package)
```

Dependencies point one way: `xcslot -> SlotCLI -> SlotKit`. Inside the Kit: `Errors/`, `Config/`, `Layout/`,
`Slot/` (lock, state, sync, prepare, housekeeping), `Xcodebuild/` (argument rewrite, output mapping, hand-out),
`Capabilities/` (the protocols and live adapters), `Runners/`, `Output/`.

The coding rules are in `.agents/rules/` (`.claude/rules` points there). Read them before writing or reviewing code:

- [coding-rules.md](.agents/rules/coding-rules.md) — SSoT / DRY / SOLID, layering, Runners, side effects, errors, tests.
- [swift-coding.md](.agents/rules/swift-coding.md) — files, access control, type selection, comments, concurrency, tests.
- [code-review.md](.agents/rules/code-review.md) — the review and refactoring checklist.
- [lint-and-format.md](.agents/rules/lint-and-format.md) — SwiftFormat, SwiftLint and my-swift-linter, rule by rule.
- [workflow.md](.agents/rules/workflow.md) — commit size, git hooks, agent hooks, docsync, CI.

Use `package` for symbols shared inside the package and `public` only for what a library product exposes (nothing).
When documentation and the existing code disagree, follow the conventions used in the existing code, and in your final
reply list every inconsistency you found between the documentation and the code.

## The invariants

- **A slot's path never changes and unchanged files keep their mtime.** Both are what makes a build incremental.
  `TreeMirror` rewrites a file only when its content differs. Anything that touches files in a slot's `src` without
  need turns the next build cold; the end-to-end test asserts zero `SwiftCompile` lines for a fresh worktree.
- **A changed file gets a new mtime.** An APFS clone carries the source's mtime, so `MirrorOperations.copy` stamps "now".
- **xcslot never models the wrapped command.** It rewrites path arguments (`ArgumentRewriter`) and nothing else. It
  adds no build settings; in particular it does not turn on Xcode's compilation cache.
- **stdout belongs to the wrapped command.** xcslot's own lines go to stderr with an `xcslot:` prefix, and its own
  failures are one JSON object on stderr with an exit code from `ErrorCode.exitCode` (100 and up, outside the range
  xcodebuild uses).
- **Expected failures are `XcslotError`s** with a closed `ErrorCode`; a thrown error of any other type is a bug and
  surfaces as `internal_error`. `XcslotEntryPoint.run` returns the exit code and never calls `exit`.
- **Never prompt.** A destructive command needs `--yes` and otherwise fails with `confirmation_required`.
- **A `next` hint names only a command in `ReadOnlyCommand`** and must run as printed.
- **A lock's owner is a pid plus that process's start time**, so a reused pid cannot hold a dead lock. A slot with a
  live lock is never removed, by anyone.
- **The on-disk formats stay readable across versions.** `state.json` (including the two-number stat and the single
  string prepare key), `owner.json` (`started` / `startedUtc`, the start time exactly as `ps -o lstart=` prints it
  under `TZ=UTC LC_ALL=C`), `repo.json`, `permit-N`, `.swept` and `.xcslot-products` are shared with the earlier
  TypeScript releases, which may run on the same Mac during an upgrade. Locks written by xcslot 0.1.4 and earlier
  (local-time start only) are no longer recognised as held.

## Project exceptions to the shared rules

- **Exit statuses.** The shared convention is 64 for invalid arguments; xcslot's own codes are 100-115 so they never
  collide with a wrapped command's status, which passes through unchanged. A usage error is 101.
- **`XcslotError` is a struct.** It carries a closed `ErrorCode` enum plus the hint, details and next commands the JSON
  contract needs; one enum per domain would not hold them.
- **AST lint thresholds** follow cq (50-line types, nesting depth 4), not x8 (30 and 3): the slot workflow is one
  Runner and a Runner that long must still be a single type.
- **`SKILL.md`** is the single source (`skills/xcslot/SKILL.md`). The CLI embeds it with `.embedInCode`, through a
  symlink in `Sources/SlotCLI/Resources`, so a Homebrew single-binary install needs no resource bundle.
- **Output tables in `docs/reference.md`** are generated from `OutputDocumentation`, and a test fails when that
  description and the Codable report types disagree or the file is stale.

## xc-cache-lb

`xc-cache-lb` is a second executable in this package (`Sources/xc-cache-lb` -> `CacheLBCLI` -> `CacheLBKit` ->
`SlotKit`). It reuses the slot session (sync, prepare, argument rewriting, output mapping, hand-out) and replaces how
a slot's build data is chosen. [docs/xc-cache-lb.md](docs/xc-cache-lb.md) is the reference; these are the invariants.

- **A candidate is immutable and belongs to a slot path.** Xcode keys build records by absolute path, so a candidate
  is only warm at the path it was built at (a clone elsewhere compiles everything). Selection is over (free slot,
  candidate saved at that slot) pairs plus a cold option, never over candidates alone. Never add a cross-slot restore.
- **Restore clones, it never moves or edits.** `SlotRestorer` clones a candidate's `src`, `DerivedData` and `state.json`
  into the slot (`clonefile(2)`, mtimes preserved: a clone back to the same path compiles 0 files).
- **`SlotResidency.clean` is cleared before anything touches the slot and set only when the slot equals a candidate.**
  A failed or killed build leaves it clear, so the slot is restored before its next use. Publishing happens only after
  a build that left reusable build data (`BuildLogDigest.leavesReusableBuild`): exit 0, or `** TEST FAILED **` with
  no failed build command but `CodeSign`. A build that failed to build, was interrupted or was killed adds and
  changes no candidate.
- **A running build holds a lease on its candidate** (a lock owned by pid and start time); `EvictionPlanner` never names
  a leased candidate, and the count and age limits are hard. The free-space floor also never removes a candidate its
  slot still equals (`SlotResidency.intact`): that clone shares every block with the slot, so deleting it frees nothing.
- **Selection is a pure function** (`CandidateSelector`, `ImpactEstimator`): a hard `BuildKey` filter, then the least
  estimated work left, with the build's own worktree only breaking ties. Do not add recency, slot number or commit
  distance as a ranking input.
- **Its root is its own** (`XC_CACHE_LB_HOME`). It never writes into `xcslot`'s slots, whose on-disk formats are shared
  with the earlier TypeScript releases. `ErrorCode` and the exit codes are `xcslot`'s.
- **Settings resolve per key: environment, then the repository's `.xcslot.json` `cacheStorage`, then the user's
  `config.json`, then the default** (`CacheLBSettings`). Storage limits are per repository on purpose; an invalid file is
  an error, never ignored.
- **Not shipped yet:** `release.yml` and `release-build.sh` build only `xcslot`.

Two things learned the hard way: `-derivedDataPath` given relative resolves against the build's working directory, so
an experiment that passes `p1/DD` from `p1/src` builds into `p1/src/p1/DD` and proves nothing; and the `permits` folder
under the root is not a repository, so tests must find the repository folder by its `repo.json`.

## When you change something

| Change                                             | Also do                                                                                                                 |
| -------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Any code                                           | `mise run check`. Test observable behaviour through `XcslotEntryPoint.run` with made-up data.                           |
| Sync, hand-out, argument rewriting, output mapping | `mise run e2e`; it is the only test that proves the build stays warm.                                                   |
| A new error code                                   | Add it to `ErrorCode` (exit code and retryability are exhaustive switches) and to the table in `docs/reference.md`.     |
| A report type or `OutputDocumentation`             | `mise run docs`; a test fails while `docs/reference.md` is stale or the two disagree.                                   |
| `skills/xcslot/SKILL.md`                           | Every `bash` line must be a real command with real options; a test checks them against the catalog.                     |
| `hooks/xcodebuild.sh`                              | `swift test --filter HookTests`, then try it in a real session with `claude --plugin-dir .`.                            |
| A new command                                      | Add its `CommandMeta` and an entry in `CommandCatalog.described`, or it is missing from `xcslot commands`.             |
| A tracked source or doc in `docsync.yml`           | Review the doc, then `mise run update-docsync-checksum`.                                                                |

## Learned the hard way

- **macOS spells one path two ways.** A slot under `/private/var/…` appears in xcodebuild's output and in debug info
  as `/var/…`. The output mapper and the dSYM remapping record both spellings (`PathSpellings`). Resolve real paths
  with `RealPath` (`realpath`), never `URL.resolvingSymlinksInPath`, which strips `/private`.
- **xcodebuild's options are single-dashed words.** A parser reads `-scheme` as a cluster of short flags, so
  `WrappedCommandSplitter` inserts `--` before the first word that is not one of xcslot's own options.
- **`git ls-files -o` lists a nested repository or worktree as one entry ending in `/`.** It is not a file.
- **Debug builds keep debug info in the slot's object files.** After the slot is rebuilt, a debugger attached to an
  older product shows wrong lines without failing. Products are handed out with a dSYM for that reason.
- **Debug app bundles keep their code in `<Name>.debug.dylib`**, not in the small launcher executable.
- **`bun fmt` reflowed HTML text, and SwiftFormat does not touch it**, but terminal text in `scripts/art/*.html` still
  lives in `<pre>`; anything else loses its line breaks, and the next `scripts/art.sh` renders it as one line.
- **A git hook exports `GIT_DIR`.** Inherited, it aims every git call at the hook's repository: tests run by a hook in
  a worktree once made the repository bare and committed into its branch. `ChildEnvironment` drops git's repository
  variables for every git call and for the wrapped command.
- **APFS is case-insensitive by default.** A case-only rename leaves two listed paths naming one file; sync renames it
  instead of deleting it. A path whose parent became a file fails `lstat` with `ENOTDIR`, not `ENOENT`
  (`FileEntryReader` treats both as missing).
- **A slot's parents can be symlinks.** A worktree that turned a symlink into a folder would have sync write through
  the slot's old link; sync replaces such a parent before copying and never removes through one.
- **Xcode hashes the whole environment into its build plan.** A variable that differs between callers (`PWD`, an
  agent's session id, `XCSLOT_WORKTREE`) makes the next build re-plan: tool probes and every Info.plist again, about
  4 s on IceCubesApp. `ChildEnvironment.forSlotCommand` gives every caller of a slot the same environment.
- **Agents pipe output into `head`.** Once the reader closes, a write to stdout or stderr fails with `EPIPE`, and a
  write to a closed pipe raises `SIGPIPE`, which kills a Swift process. `XcslotEntryPoint.main` ignores `SIGPIPE` and
  `CLIOutput.live` drops later output, so the wrapped command still finishes and its exit code comes back.
  swift-subprocess resets every signal disposition in the child, so ignoring `SIGPIPE`, `SIGINT`, `SIGTERM` and
  `SIGHUP` here (to forward them) does not make `xcodebuild` immune to them.
- **A regular expression with an unbounded look-behind is not available in ICU.** `PathMapper` scans bytes by hand;
  a line that mentions no slot path passes through as raw bytes, never decoded.
- **`xcodebuild -list` without `-derivedDataPath` writes package checkouts into Xcode's default DerivedData.**
  Metadata queries go through the slot too.
- **A sync stats every mirrored file on both sides.** `FileEntryReader` calls `lstat(2)` directly: through
  `FileManager.attributesOfItem` the same sync took 2.2 s on a 15,000-file repository where a warm one now takes
  0.3 s. It also yields the nanosecond mtime and the full `st_mode`, as the earlier releases recorded them.
- **`FileHandle` is only for tails of files.** `MachOProbe` reads four bytes and `RunLog` appends to a log that can
  run to hundreds of megabytes; everything else goes through `FileManagerProtocol`.

## Releases

A tag `vX.Y.Z` that matches `XcslotVersion.current` runs `.github/workflows/release.yml`: tests, the end-to-end test,
both macOS binaries, checksums, a GitHub Release, then the Homebrew formula pushed to the tap with the tap's deploy
key. Never publish from a local machine, and never move or delete a release tag.
