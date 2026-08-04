# noise-watch

Who just made noise on this Mac.

```sh
noise-watch
```

One snapshot: recent CoreAudio output clients + recent Notification Center
senders. Then exit. That is the whole product.

## Install

```sh
brew tap nwalker85/tools
brew install noise-watch
```

From source:

```sh
git clone https://github.com/nwalker85/noise-watch
cd noise-watch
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
- Resolves display names through AppKit (`NSWorkspace` / running apps / `proc_pidpath`)
- Optional live mode for catching short chirps

It does not mute apps, edit preferences, or phone home.

## Layout

| Target | Role |
|--------|------|
| `NoiseWatchCore` | library: CoreAudio, notifications, formatting |
| `NoiseWatchCLI` | executable: [ArgumentParser](https://github.com/apple/swift-argument-parser) |

## See also

[The Beep](https://ravenhelm.ai/signals/the-beep/) — the field note that shipped this tool.

## License

MIT
