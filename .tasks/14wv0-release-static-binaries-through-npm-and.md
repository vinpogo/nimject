---
id: 14wv0
title: Release static binaries through npm and nix
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T17:11:43Z
source: conversation
done_when:
  - tagged releases build static binaries for linux, macos and windows
  - "`npx @vingy/nimject` runs the binary for the machine"
  - a flake builds and checks it
  - CI runs every test suite and fails when one does
---
## Sketch
Copy nimver's `release.yml`, `package.yml`, `tests.yml`, `bin/nimver.mjs` and `flake.nix`.
