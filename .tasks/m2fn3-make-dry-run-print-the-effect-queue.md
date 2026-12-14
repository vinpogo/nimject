---
id: m2fn3
title: Make --dry-run print the effect queue
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T19:18:40Z
source: conversation
related:
  - src/effects.nim
done_when:
  - "`--dry-run` on a changing command prints the descriptions and performs nothing"
---
## Sketch
Effects are data and `describe` says what each does, so this is the flag:
`run` prints `describe` of every effect that `changesFiles` instead of
performing it. The CLI has per-command options only; a flag every changing
command declares, or a global one in the CLI, is the open question.
