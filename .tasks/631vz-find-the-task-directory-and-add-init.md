---
id: 631vz
title: Find the task directory and add init
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T17:11:43Z
source: conversation
related:
  - src/nimject.nim
done_when:
  - commands find `.tasks/` walking up to the repository root (§4)
  - "`nimject init` creates it at the root and says so; running it again is not an error"
---
## Why
First command, and every other command needs the lookup.
