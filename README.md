<h1 align="center">xc-cache-lb</h1>

<p align="center">Cache-aware Xcode builds: every build starts from the saved cache that leaves it the least to compile.</p>

<p align="center">
  <a href="https://github.com/Ryu0118/xc-cache-lb/actions/workflows/test.yml">
    <img src="https://github.com/Ryu0118/xc-cache-lb/actions/workflows/test.yml/badge.svg?branch=xc-cache-lb" alt="Tests" />
  </a>
  <a href="LICENSE">
    <img src=".github/assets/chips/license.svg" alt="MIT License" />
  </a>
</p>

`xc-cache-lb` runs `xcodebuild` in one of a few slots, like `xcslot`, but a slot's build data is not tied to the
worktree that used it last. Every successful build is saved as an immutable **candidate**. The next build is placed
by the estimated amount of work each (free slot, saved candidate) pair leaves, from the build key, the files that
differ (uncommitted and untracked ones included) and what they impact, so seven worktrees on three slots build three
at a time without queueing behind one cache.

```sh
xc-cache-lb xcodebuild -scheme App -destination 'generic/platform=iOS Simulator' build
xc-cache-lb plan -scheme App build   # how this build would pick its cache; nothing is changed
xc-cache-lb status                   # slots, candidates, what pruning would remove
xc-cache-lb prune --dry-run          # apply the storage policy
```

This repository is a fork of [ertembiyik/xcslot](https://github.com/ertembiyik/xcslot), rewritten in Swift, and it is
not released yet: build it with `swift build -c release`, which produces `.build/release/xc-cache-lb` and
`.build/release/xcslot`. The pick, the constraints it keeps, the storage limits (per repository and per user, in
config files) and what was measured on a 26,000-file project are in [docs/xc-cache-lb.md](docs/xc-cache-lb.md).

## xcslot

The first executable, and the base of `xc-cache-lb`: it keeps the slot's data tied to the worktree that last built
there. The sections below describe it. The installation lines name the upstream project's releases, tap and plugin,
which this fork does not publish.

<p align="center">
  <img src=".github/assets/header.png" alt="Two terminals on a Mac building the same new worktree: plain xcodebuild compiles 1,510 Swift files in 85 s, xcslot xcodebuild compiles none in 3.9 s" width="100%" />
</p>

Every agent gets its own git worktree, and every fresh worktree builds from scratch: Xcode reuses build data
only at the same path with the same file timestamps. `xcslot` keeps a few build slots at fixed paths, mirrors
your worktree into a free one and runs your build there. The first build of a new worktree becomes an
incremental one.

```sh
xcslot xcodebuild -scheme App -destination 'generic/platform=iOS Simulator' build
```

Put `xcslot` in front of the command you already run. Every argument passes through, and the output and exit
code come back unchanged, with paths pointing at your worktree.

Works with any coding agent that runs shell commands: Claude Code, Codex, Cursor and the rest. Builds Xcode
projects and workspaces, Tuist (generated inside the slot), Swift packages and any generator you declare in
`.xcslot.json`. On [IceCubesApp](https://github.com/Dimillian/IceCubesApp), a fresh worktree's
first build drops from 85 s to 3.9 s; [benchmarks](docs/benchmarks.md) has the method and more numbers.

### Install

#### The CLI

```sh
brew install ertembiyik/tap/xcslot
```

macOS, Apple silicon and Intel. To build it yourself, with Xcode 26 or later: `swift build -c release`, and the binary
is `.build/release/xcslot`.

#### Your agent

Then connect your agent so it builds through xcslot. In Claude Code (2.1.275 or later), the plugin adds the skill
and a hook that sends every `xcodebuild` through xcslot:

```text
/plugin install xcslot --marketplace ertembiyik/xcslot
```

Codex, Cursor and other agents get the skill:

```sh
npx skills add ertembiyik/xcslot -g
```

#### Or let your agent do both

Paste this into it, in your repository:

```text
Set up xcslot for this repository following https://raw.githubusercontent.com/ertembiyik/xcslot/main/docs/installation.md
```

[Installation](docs/installation.md) has the rest: older Claude Code, what the plugin's hook does, apps that create
worktrees, CI.

### Quick start

In a worktree, run your usual build with `xcslot` in front. A new slot's first build is a cold one:

```sh
xcslot xcodebuild -scheme App build
```

Run the same command in another worktree that was never built. It takes seconds, because nothing needs
recompiling, and prints two lines of its own on stderr:

```console
$ xcslot xcodebuild -scheme IceCubesApp build
xcslot: slot 1: synced 0 changed files in 0.3s
** BUILD SUCCEEDED **
xcslot: slot 1: xcodebuild exited 0 after 3.7s; products: ~/Library/Developer/xcslot/IceCubesApp-accf84b1/1/DerivedData/Build/Products (valid until the next build in slot 1); log: ~/Library/Developer/xcslot/IceCubesApp-accf84b1/logs/2026-11-24T04-56-12.256Z-slot1.log
```

| Command                                                 | What it does                                           |
| ------------------------------------------------------- | ------------------------------------------------------ |
| `xcslot run -- swift test`                              | Any other build command, in the slot's copy of the cwd |
| `xcslot xcodebuild --products-to out -scheme App build` | Keeps the built app, with debug symbols                |
| `xcslot status`                                         | Who holds which slot right now                         |

### For coding agents

xcslot is built to be driven by an agent: it never prompts, it says who it is waiting for, and its own
failures are one JSON object with a code, a hint and a safe next command. The skill from
[Install](#install) is four rules and fits in a screen. Without skills, one line in `AGENTS.md` does it:

```md
Build and test through xcslot: `xcslot xcodebuild <the usual arguments>`. `xcslot commands --json` lists the rest.
```

Any git worktree works, including the ones Claude Code, Codex and Cursor create: every worktree of a
repository shares its slots, and deleting one needs no cleanup.

Give each agent its own simulator as well; [Simlock](https://github.com/callstackincubator/simlock) leases
them, and `-destination id=<udid>` passes straight through.

### How it works

- **A slot is a folder that never moves**, with a checkout of your repository and its own DerivedData.
- **Your worktree is mirrored into it.** Only files whose content differs are rewritten, so everything else
  keeps its timestamp and Xcode sees an incremental build.
- **The build runs there, and the results come back**: output with paths rewritten to your worktree, files
  the build wrote (snapshots, `Package.resolved`), and products with debug symbols that still map to your
  sources after the slot moves on.
- **Slots are shared.** A few per repository, with a machine-wide cap on builds at once. A busy slot is
  waited for, and the wait names the holder.
- **Disk stays bounded.** About one DerivedData per slot, however many worktrees you make. The checkout in a
  slot is APFS clones of your files, so it takes almost no space; slots do not share DerivedData.

More in [How it works](docs/how-it-works.md), and per project type in [Configuration](docs/configuration.md).

### What it does not do

- A new slot's first build is a cold build. Three slots mean up to three cold builds per repository.
- A slot is warm for the tree it built last. A worktree far from that tree rebuilds what differs, as a
  checkout in place would. A one-file edit costs the same as anywhere.
- Build inputs outside the repository (a `../Shared` folder) are not mirrored.
- Xcode's own window does not use slots.
- It adds no build settings and does not turn on Xcode's compilation cache.

## Documentation

[xc-cache-lb](docs/xc-cache-lb.md) · [How it works](docs/how-it-works.md) · [Reference](docs/reference.md) ·
[Configuration](docs/configuration.md) · [Benchmarks](docs/benchmarks.md) · [Contributing](AGENTS.md)

## License

MIT. See [LICENSE](LICENSE).
