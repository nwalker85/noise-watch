#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BIN=""
if [[ -x .build/release/noise-watch ]]; then
  BIN=.build/release/noise-watch
elif [[ -x .build/debug/noise-watch ]]; then
  BIN=.build/debug/noise-watch
else
  swift build --disable-sandbox
  BIN=.build/debug/noise-watch
fi

"$BIN" --version | grep -q '0\.'
"$BIN" --help >/dev/null
"$BIN" --no-notifications >/dev/null
"$BIN" --json --no-notifications | head -n 1 >/dev/null || true
echo "smoke ok: $BIN"
