# xc-cache-lb

`xc-cache-lb` is a second executable built from the same package as `xcslot`. It runs `xcodebuild` in one of a few
slots, like `xcslot`, but it does not tie a slot's build data to the worktree that last used it. Every successful build
is saved as a **candidate**, and each new build starts from the candidate that leaves it the least to do.

```sh
xc-cache-lb xcodebuild -scheme App -destination 'generic/platform=iOS Simulator' build
xc-cache-lb plan -scheme App build     # how this build would pick its cache; nothing is taken or changed
xc-cache-lb status                     # slots, saved candidates, what pruning would remove
xc-cache-lb prune --dry-run            # apply the storage policy (without --dry-run, for real)
```

Output follows `xcslot`'s rules: stdout belongs to `xcodebuild`, xc-cache-lb's own lines go to stderr prefixed
`xc-cache-lb:`, its failures are one JSON object on stderr with an exit code of 100 or more, and `status`, `plan` and
`prune` print JSON when piped or with `--json`.

## Slots, candidates and what a build starts from

- A **slot** is a place to build: a fixed path with a `src` checkout and a `DerivedData`. The number of slots is the
  number of builds that run at once. Further builds wait; a build never waits for one particular slot.
- A **candidate** is an immutable APFS clone of a slot's `src`, `DerivedData` and mirror state, taken right after a
  build that left reusable build data, with the inputs it was built from. Candidates are never written to.
- Starting a build: the best (free slot, candidate saved at that slot's path) pair is chosen, the candidate is cloned
  into the slot, the worktree is synced over it (only changed files are rewritten, so unchanged files keep their mtime),
  and `xcodebuild` runs there. The candidate stays as it was, so it is still an option for the next build.
- After a successful build the slot is saved as a new candidate. So it is after a build that built and then failed only
  its tests (`** TEST FAILED **` with no failed build command), or whose only failed build commands were `CodeSign`:
  its products are as good as a successful build's, and `codesign --force` is redone by the next build. A build that
  compiled nothing on an identical tree adds none. A build that failed to build (any other failed command, `** BUILD
  FAILED **`, `** TEST BUILD FAILED **`), was interrupted or was ended by a signal adds none and never touches a
  candidate; the slot it ran in is marked unclean and is restored from a candidate before it is used again.

A slot number is not tied to a worktree: any worktree can run in any free slot, and a worktree's later builds start
from whichever candidate suits them.

## How the candidate is chosen

1. **Build key (a hard filter).** Project or workspace, scheme or target, configuration, SDK, destination (without `id=` and `name=`, so any simulator
   of the same platform and OS matches), architecture,
   `KEY=VALUE` settings, `-xcconfig`, `-toolchain`, other options that change the build, the folder `xcodebuild` runs
   in, and the Xcode build number with `DEVELOPER_DIR` and `TOOLCHAINS`. A candidate whose lineage never built the key
   is not an option, however few files differ. An omitted option is its own value (no `-configuration` is not `Debug`).
   Output paths and verbosity are not part of the key.
2. **Input difference.** Every build records a manifest of the files a slot mirrors with their git blob ids, uncommitted
   edits and untracked files included. The files whose blob differs between the build and a candidate are the change.
3. **Estimated work left**, in source files:
   - a changed source file costs itself plus the files its module drags along (3 per changed file, at most the module);
   - targets that depend on a changed target cost a quarter of their size; the target of each file and the dependency
     edges are learned from earlier builds' logs (`knowledge.json`), and fall back to folders when nothing is known;
   - a changed project file, package manifest or `.xcconfig` costs half the tree; a changed resource costs 0.3;
     documents cost nothing;
   - restoring a candidate costs a little (1% of a cold build) when the slot does not already hold it, because
     the restore clones the checkout and build data back (see the measurements below), so among near-equal options
     the one the slot holds wins;
   - an action that does more than the candidate's builds (tests after a plain build) adds a share;
   - **what earlier builds actually did**: every successful start from a candidate compares the source files the build
     compiled with the estimate. A candidate that kept compiling more than estimated is ranked up to 3 times farther
     (smoothed); one that compiled less is not rewarded, so history never lets one candidate beat an equal one.
4. **Choosing.** The option with the least work left wins. Options within 1% of the best (at least half a file) are
   treated as equal, and then a candidate from the build's own worktree wins, then the newer and the more often used. A
   cold slot is always an option; with no candidate it is the emptier slot.

Same worktree is therefore a tie-breaker, never a preference. Nothing selects by recency, slot number, worktree name,
commit distance or the number of changed files alone.

`xc-cache-lb plan` also shows about how long an option takes: the work left times the seconds per compiled file of the
largest recorded build. Durations are shown, not ranked on, and are only as good as that one build.

## Measured on a real project

A workspace of 3,129 Swift files in 14 local packages, the `AppFeature` scheme, iOS Simulator, Xcode 27.2: a cold build
compiles 3,277 Swift files (the project's and its dependencies'). Counts are Swift files compiled, not seconds: the Mac
was under a load average of 30 to 170 from other work. One slot; B is `HEAD~10` (43 Swift files differ from A), C is
`HEAD~25` (74 differ), and the last build is A with an uncommitted public symbol added to a shared module.

| Build              | xcslot | xc-cache-lb | xc-cache-lb started from                         |
| ------------------ | -----: | ----------: | ------------------------------------------------ |
| A (cold)           |  3,277 |       3,277 | nothing                                          |
| B                  |    246 |         246 | A                                                |
| A again            |    243 |           0 | A's own candidate (restored)                     |
| C                  |    693 |         596 | B's candidate (A's would have compiled 693)      |
| A + uncommitted    |  1,096 |       1,061 | A's candidate (B's: 1,068; C's: 1,096)           |
| after the cold one |  2,278 |       1,903 |                                                  |

- **The choice was the best of the options in both cases that had a choice.** The estimate ranked them the same way the
  builds did. The estimate is not accurate in size: it said 351 against 1,189 files for C and the builds said 596
  against 693, and for the shared-module edit it said 275 against a real 1,061, because a new public symbol makes
  almost every dependent recompile and the estimator only counts a quarter of them. Two comparisons are a small sample.
- **Planning is not caused by a restore; it follows the caller's environment.** Two builds of unchanged A that both
  restored the same candidate printed different build description signatures, and the build that found the slot
  holding A printed none, while its environment matched the one before. A re-run with the environment held fixed (a
  clone of the build data, of the checkout, and of both, on this project) planned nothing. On a toy package, changing
  the value of any one variable (`HERDR_PANE_ID`, `PATH`, anything but `TMPDIR`) planned the build again. xcslot and
  xc-cache-lb now leave out more per-terminal variables, but the benchmark's own variables were not recorded, so which
  one differed in these builds is not known. xcslot planned in 4 of the 5 builds, xc-cache-lb in all 5.
- **A restore costs the clone, which is real.** Cloning this project's checkout (26,000 files) took about 30 s and its
  build data about 6 s on a loaded machine, so a restore is charged 1 % of a cold build in the estimate and a slot that
  already holds the candidate wins a near-tie.
- **Disk.** The first candidate cost about 1.1 GB on top of the 13.4 GB the slot itself takes; each later one cost the
  blocks that differ from its neighbour (0.7 to 3.2 GB here). The volume was shared with other work, so these are
  indications, not totals.
- Getting this project to build at all needed its ignored inputs in the slot (`Packages/ScipioPackage/XCFrameworks`,
  the generated `Generated/` folders and the OpenAPI specs) through `sync.includeIgnored`, XCFrameworks built with the
  installed Xcode, and specs generated from the worktree's own `workers/`. A worktree whose generated files are older
  than its sources fails to build in either tool.

## Constraints that remain

- **A candidate is only warm at the path it was built at.** Xcode keys its build records by absolute path, so a
  candidate cloned to another slot compiles everything again (measured: the same number of compile steps as a cold build). A candidate therefore
  belongs to its slot: "B uses A's cache" means B runs in the slot where A's candidate lives. While that slot is busy,
  a build takes another free slot and starts from a candidate saved there, or cold. The caches spread over the slots
  as builds run concurrently.
- The estimate ranks candidates; Xcode decides what to rebuild. It guarantees nothing about correctness or speed.
- Learned target mapping and dependency edges come from successful builds' logs; until the first build it falls back
  to folders (`Sources/Name`).
- Clones share blocks until either side changes, so bytes cannot be attributed to one candidate and the limits are counts.
- Restoring clones the checkout and build data with `clonefile(2)`, plus deleting the replaced data, which is done
  after the slot is released: about a third of a second per 12,000 files on an idle Mac, and about 36 s for the
  26,000-file project measured above on a loaded one. On a volume without clones it is a full copy.

## Storage

Per repository, candidates are limited by count (`XC_CACHE_LB_MAX_CANDIDATES`, `XC_CACHE_LB_MAX_PER_SLOT`), by age
without being picked (`XC_CACHE_LB_MAX_AGE_DAYS`) and by a free-space floor (`XC_CACHE_LB_MIN_FREE_GB`). Pruning runs
before every build, after every saved build and with `xc-cache-lb prune`: builds of other worktrees can fill the
volume while one runs, so the next one makes room before it writes. It removes the least valuable first, where value is hits and the
work they saved, halved every 3 days unused and divided by four for each newer candidate of the same worktree at the
same slot, so one worktree iterating cannot push the others out. Folders left by a publish that crashed are removed
after an hour. The newest candidate of each build key is kept while the limits allow, and
the limits always win. A candidate a running build holds (a lease owned by a pid and its start time) is never removed:
leases are taken and candidates removed under one per-repository lock, so a candidate is either seen as held or gone.
Candidates are clones that share blocks, so no byte count can be given to one of them; the free-space floor is what
bounds the bytes. Below it, the least valuable candidate is removed and deleted, free space is measured again, and this
repeats until the volume is above the floor or only held candidates are left. A candidate its slot's directory still
equals is never removed for space: it shares every block with the slot, so deleting it frees next to nothing and only
costs the next build in that slot its warm start. Once a later build changes the slot, the candidate's blocks are its
own and it can go. What a clone frees cannot be known in
advance, so `prune --dry-run` and `status` name only the first one. The default floor is the larger of 50 GB and a
tenth of the volume, because one saved cache of a large app is tens of gigabytes.

## Sweeping what nobody uses

Pruning keeps one repository within its limits, but only runs when that repository builds. A sweep covers the rest,
once a day at the start of a build and on demand with `xc-cache-lb prune --sweep`:

- a repository whose main checkout is gone loses its slots, candidates and folder (and git forgets the slots, which
  are worktrees);
- a repository that nothing built in for longer than its `maxAgeDays` loses everything the same way, since it is only
  a cache and costs one cold build to bring back;
- in a repository in use, a slot idle for longer than `maxAgeDays`, or numbered above the slot count and idle for a
  day, is removed.

A slot with a live lock and a candidate with a live lease are never removed.

## Settings

Each value comes from, in this order: its environment variable, the repository's `.xcslot.json` (`cacheStorage`, the
storage limits only), xc-cache-lb's user config, and a default. The storage limits are per repository because what
one repository's build data weighs can be a hundred times another's.

User config: `$XC_CACHE_LB_CONFIG`, else `$XDG_CONFIG_HOME/xc-cache-lb/config.json` (default `~/.config/xc-cache-lb/config.json`).
A file with an unknown key or a value out of range is rejected with `state_invalid`; nothing is silently ignored.

```json
{ "slots": 3, "waitSeconds": 3600, "root": "/Volumes/Fast/xc-cache-lb",
  "cacheStorage": { "maxCandidates": 12, "maxPerSlot": 4, "maxAgeDays": 14, "minFreeGB": 100 } }
```

`.xcslot.json` in the repository: `{ "cacheStorage": { "maxCandidates": 6, "minFreeGB": 60 } }`.

| Setting                            | Environment variable         | Default                           | Meaning                                                   |
| ---------------------------------- | ---------------------------- | --------------------------------- | --------------------------------------------------------- |
| `root`                             | `XC_CACHE_LB_HOME`           | `~/Library/Developer/xc-cache-lb` | Where slots, candidates and logs live. Moving it is cold. |
| `slots`                            | `XC_CACHE_LB_SLOTS`          | 3                                 | Builds that run at once (1-16). `--slots` overrides.      |
| `waitSeconds`                      | `XC_CACHE_LB_WAIT`           | 3600                              | Seconds to wait for a free slot. `--wait`, `--no-wait`.   |
| `cacheStorage.maxCandidates`       | `XC_CACHE_LB_MAX_CANDIDATES` | 12                                | Candidates kept per repository.                           |
| `cacheStorage.maxPerSlot`          | `XC_CACHE_LB_MAX_PER_SLOT`   | 4                                 | Candidates kept at one slot's path.                       |
| `cacheStorage.maxAgeDays`          | `XC_CACHE_LB_MAX_AGE_DAYS`   | 14                                | Days a candidate is kept without being picked.            |
| `cacheStorage.minFreeGB`           | `XC_CACHE_LB_MIN_FREE_GB`    | 50 or 10% of the volume, larger   | Free space the volume keeps; 0 turns the floor off.       |

`xc-cache-lb` keeps its own root and does not read or write `xcslot`'s slots. Per-repository `.xcslot.json`
(`prepare` steps, `includeIgnored`) is honoured as for `xcslot`.
