# noise-watch

This repository owns the Swift source for the `noise-watch` macOS CLI.

## Boundaries

- Keep the tool macOS-only unless a cross-platform abstraction is explicitly
  designed. The implementation relies on AppKit, CoreAudio, and macOS
  Notification Center files.
- Do not hardcode secrets or user-specific credentials.
- Do not edit `/Applications/Cursor.app` or other app bundles to silence apps.
  Prefer user settings, Notification Center preferences, and reversible local
  configuration.
- Use `apply_patch` for source and documentation edits.

## Build And Verify

```sh
swift build
swift run noise-watch --once --notifications
swift build -c release
```

For Homebrew packaging, update the private tap repository:

```sh
brew tap nate/tools ssh://git@hrafngud.taild7ad1f.ts.net:2222/nate/homebrew-tools.git
brew install nate/tools/noise-watch
```

## Release Notes

Use SemVer. Until the CLI behavior settles, releases stay under `0.y.z`.
Breaking CLI flag or JSON output changes require a MINOR bump while the project
is pre-1.0.
