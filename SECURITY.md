# Security Policy

## Scope

`noise-watch` is a local macOS diagnostic CLI. It reads CoreAudio process
client state and Notification Center SQLite databases on the local machine.

## Reporting

Report security issues privately to Nate Walker (`nate@ravenhelm.co`). Do not
open a public issue for vulnerabilities that expose notification content or
local process data.

## Non-goals

- The tool does not send data off-machine.
- The tool does not modify Notification Center preferences or app bundles.
- The tool does not require network access.
