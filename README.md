# noise-watch

`noise-watch` is a macOS CLI for identifying which local apps are producing
audio or notification noise.

It polls CoreAudio process clients, decodes recent Notification Center records,
and prints the app, bundle ID, notification auth state, and notification text
when available.

## Install

Once the private Forgejo tap is pushed:

```sh
brew tap nate/tools ssh://git@hrafngud.taild7ad1f.ts.net:2222/nate/homebrew-tools.git
brew install nate/tools/noise-watch
```

## Usage

```sh
noise-watch --once --notifications --active-window 300
noise-watch --notifications --log-hints
noise-watch --json --interval 0.02
```

Useful flags:

- `--once`: print one snapshot and exit.
- `--notifications`: include recent macOS Notification Center senders and text.
- `--log-hints`: stream short-lived notification and system-sound hints.
- `--json`: emit machine-readable CoreAudio output events.
- `--interval seconds`: set the CoreAudio polling interval.
- `--active-window seconds`: keep recently noisy apps visible for this long.

## Development

```sh
swift build
swift run noise-watch --once --notifications
swift build -c release
```

The tool is macOS-only because it uses AppKit, CoreAudio, and macOS
Notification Center storage.
