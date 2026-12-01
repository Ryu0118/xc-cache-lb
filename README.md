<h1 align="center">xc-cache-lb</h1>

<p align="center">Cache-aware Xcode builds: every build starts from the saved cache that leaves it the least to compile.</p>

<p align="center">
  <a href="https://github.com/Ryu0118/xc-cache-lb/actions/workflows/test.yml">
    <img src="https://github.com/Ryu0118/xc-cache-lb/actions/workflows/test.yml/badge.svg?branch=main" alt="Tests" />
  </a>
  <a href="LICENSE">
    <img src=".github/assets/chips/license.svg" alt="MIT License" />
  </a>
</p>

Xcode reuses build data only at the same path with the same file timestamps, so a fresh git worktree builds from
scratch. `xc-cache-lb` keeps a few **slots** (fixed build paths), saves every successful build as an immutable
**candidate**, and starts each new build from the candidate that leaves it the least to compile. The number of slots is
the number of builds that run at once: seven worktrees on three slots build three at a time, and no build waits for
one particular cache.

```sh
xc-cache-lb xcodebuild -scheme App -destination 'generic/platform=iOS Simulator' build
```

Put `xc-cache-lb` in front of the command you already run. Every argument passes through, and the output and exit code
come back unchanged, with paths pointing at your worktree.

## Install

Not released yet. With Xcode 26 or later:

```sh
swift build -c release   # .build/release/xc-cache-lb
```

## Use

| Command                                                   | What it does                                                           |
| --------------------------------------------------------- | ---------------------------------------------------------------------- |
| `xc-cache-lb xcodebuild <arguments>`                      | Builds in a free slot, started from the best candidate                 |
| `xc-cache-lb plan <arguments>`                            | Shows how a build would pick its cache; takes no slot, changes nothing |
| `xc-cache-lb status`                                      | The repository's slots, its candidates, and what pruning would remove  |
| `xc-cache-lb prune [--dry-run] [--sweep]`                 | Applies the storage policy; `--sweep` also removes unused repositories |

Its own lines go to stderr with an `xc-cache-lb:` prefix, stdout belongs to `xcodebuild`, and its failures are one JSON
object on stderr with an exit code of 100 or more. `status`, `plan` and `prune` print JSON when piped.

## How a candidate is chosen

1. **Build key, a hard filter.** Project or workspace, scheme, configuration, SDK, destination, architecture, settings
   and the Xcode build number. A candidate that never built this key is not an option.
2. **Input difference.** Each build records its files with git blob ids, uncommitted and untracked ones included.
3. **Estimated work left**, in source files, from what changed and what depends on it (learned from earlier builds' logs),
   corrected by how much the candidate's earlier builds really compiled.
4. **The least work wins.** The build's own worktree only breaks ties. Nothing selects by recency, slot number or
   commit distance.

A candidate is only warm at the path it was built at, so the choice is over (free slot, candidate saved at that slot)
pairs, plus a cold slot. [docs/xc-cache-lb.md](docs/xc-cache-lb.md) has the details, the constraints that remain, and a
measurement on a 26,000-file project (1,903 Swift files compiled instead of 2,278 after the cold build).

## Storage

Candidates are APFS clones, so they share blocks. Per repository they are limited by count, by age and by a free-space
floor, and the least valuable go first (hits, work saved, age); a candidate a running build uses is never removed. A
daily sweep removes repositories and slots nobody uses. Every limit can be set per repository (`.xcslot.json`), per user
(`~/.config/xc-cache-lb/config.json`) or by environment variable; see [Configuration](docs/configuration.md).

## xcslot

This package also builds `xcslot`, the tool `xc-cache-lb` grew from: it ties a slot's build data to the worktree that
built there last. It is described in [docs/xcslot.md](docs/xcslot.md). The two keep separate roots and never touch each
other's slots.

## Documentation

[xc-cache-lb](docs/xc-cache-lb.md) · [Configuration](docs/configuration.md) · [How it works](docs/how-it-works.md) ·
[Reference](docs/reference.md) · [xcslot](docs/xcslot.md) · [Benchmarks](docs/benchmarks.md) ·
[Contributing](AGENTS.md)

This is a fork of [ertembiyik/xcslot](https://github.com/ertembiyik/xcslot), rewritten in Swift.

## License

MIT. See [LICENSE](LICENSE).
