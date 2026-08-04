# Changelog

All notable changes to `noise-watch` are recorded here.

The project follows SemVer while staying pre-1.0 during early CLI iteration.

## 0.3.0 - 2026-08-04

- Austere default: bare `noise-watch` is one-shot with notifications, then exit.
- Add `--watch` for the previous live-table mode.
- Add `--no-notifications`, `--version` / `-V`; `--help` exits 0.
- Default active window 30s; skip screen clear in one-shot mode.
- Split into `NoiseWatchCore` library + `NoiseWatchCLI` (Apple ArgumentParser).
- Read Notification Center via system SQLite3 C API (no `/usr/bin/sqlite3` shell-out).
- Resolve app names via `NSWorkspace` / running apps / `proc_pidpath` (no Applications tree walk).
- Encode JSON with `JSONEncoder` + `Encodable` DTO.
- Add MIT license, package-surface contract, SECURITY, smoke script, Forgejo CI stub.
- Align release posture with Project Factory Homebrew CLI precedent (gap-applied; no bulk template overwrite).

## 0.1.0 - 2026-07-09

- Add CoreAudio process output polling.
- Add recent macOS notification sender and payload decoding.
- Add JSON output, one-shot mode, log hints, and active-window controls.
- Package as a SwiftPM executable for Homebrew tap installation.
