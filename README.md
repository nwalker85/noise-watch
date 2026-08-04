# noise-watch

Who just made noise on this Mac.

```sh
noise-watch
```

One snapshot: recent CoreAudio output clients + recent Notification Center
senders. Then exit. That is the whole product.

## Install

Homebrew (private tap today; public GitHub mirror for installers):

```sh
brew tap nate/tools ssh://git@hrafngud.taild7ad1f.ts.net:2222/nate/homebrew-tools.git
brew install nate/tools/noise-watch
```

From source:

```sh
swift build -c release --disable-sandbox
cp .build/release/noise-watch /usr/local/bin/   # or anywhere on PATH
```

## Usage

```sh
noise-watch                         # default: one-shot + notifications
noise-watch --watch                 # live table
noise-watch --json                  # machine-readable lines
noise-watch --no-notifications      # audio clients only
noise-watch --version
```

## What it does

- Polls CoreAudio process clients (who is actually holding audio output)
- Reads Notification Center's on-disk records via the system SQLite library
- Resolves display names through AppKit (`NSWorkspace` / running apps)
- Optional live mode for catching short chirps

It does not mute apps, edit preferences, or phone home.

## Layout

| Target | Role |
|--------|------|
| `NoiseWatchCore` | library: CoreAudio, notifications, formatting |
| `NoiseWatchCLI` | executable: [ArgumentParser](https://github.com/apple/swift-argument-parser) |

## Project Factory note

There is not yet a `swift-cli` lane in `repo-baselines`. This repo is the living
precedent (`package-surface.json`). After `0.3.0` lands, promote a
`templates/swift-cli` baseline from this shape — do not bulk-apply templates
onto this repo.

## License

MIT
