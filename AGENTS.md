# noise-watch

This repository owns the Swift source for the `noise-watch` macOS CLI.

## Source Of Truth

- Primary git: Forgejo `nate/noise-watch`
- Package surface: `package-surface.json` (Homebrew tap `nate/tools`)
- Formula: `nate/homebrew-tools` → `Formula/noise-watch.rb`

## Publication Classification

**Publication classification: open-source project.** Published at
`nwalker85/noise-watch` under the MIT licence, so anything committed here must
be publishable: no credentials, customer data, private hostnames, or
third-party code the MIT licence cannot cover.

## Guardrails

- Keep the tool macOS-only unless a cross-platform abstraction is explicitly
  designed. The implementation relies on AppKit, CoreAudio, and macOS
  Notification Center files.
- Do not hardcode secrets or user-specific credentials.
- Do not edit `/Applications/Cursor.app` or other app bundles to silence apps.
  Prefer user settings, Notification Center preferences, and reversible local
  configuration.
- Never push directly to `main`. PR process always.
- Do not bulk-apply Project Factory templates onto this existing repo. Gap-apply
  only; promote a `swift-cli` baseline after this harden ships.

## Build And Verify

```sh
swift build -c release --disable-sandbox
swift test --disable-sandbox
./scripts/smoke.sh
swift run noise-watch --no-notifications
```

## Layout

- `NoiseWatchCore` — CoreAudio, Notification Center SQLite, formatting
- `NoiseWatchCLI` — Apple ArgumentParser entrypoint (`noise-watch`)
- Homebrew formula lives in `nate/homebrew-tools`

## Release

1. Bump `noiseWatchVersion` in `Sources/NoiseWatchCore/Models.swift` and `CHANGELOG.md`.
2. Tag `vX.Y.Z` on Forgejo after PR merge.
3. Update `Formula/noise-watch.rb` in `homebrew-tools` (url tag + revision + license).
4. Mirror tag to public GitHub `nwalker85/noise-watch` when publication_status requires it.
5. `brew reinstall nate/tools/noise-watch` and smoke.
