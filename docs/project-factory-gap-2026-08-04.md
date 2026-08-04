# Gap analysis — Project Factory alignment (2026-08-04)

## Decision

Gap-apply baseline contracts onto `noise-watch`. Do **not** regenerate the repo
from Project Factory (`AGENTS.md` forbids bulk-apply on existing repos).

## Lane reality

| Need | Factory today | Action |
|------|---------------|--------|
| Swift CLI | **missing** (`swift-app` exists; no `swift-cli`) | This repo is the living precedent via `package-surface.json` |
| Homebrew CLI | `rust-cli` / `rust-tui` + `nate/tools` | Mirror release ladder, not Rust files |
| Base docs/CI | `templates/base` | Added LICENSE, SECURITY, package-surface, smoke, Forgejo workflow stub |

## Follow-up (separate PR, repo-baselines)

Add `templates/swift-cli` derived from this repo's shape after `0.3.0` proves
brew reinstall + smoke. Register lane in `project-factory` release-lanes.json
with `registry_target: homebrew-tap`.
