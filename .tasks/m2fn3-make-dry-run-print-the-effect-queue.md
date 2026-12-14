---
id: m2fn3
title: Make --dry-run print the effect queue
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T17:11:43Z
source: conversation
related:
  - src/effects.nim
done_when:
  - every effect carries a description of what it does
  - "`--dry-run` on a changing command prints the descriptions and performs nothing"
---
## Why
Effects are bare closures, so there is nothing to print yet.
