---
id: g5h9h
title: Quote every value a YAML reader could take for something other than text
status: open
created: 2026-12-15T17:05:15Z
updated: 2026-12-15T17:05:15Z
source: conversation
related:
  - src/core/taskformat.nim
done_when:
  - titles `.inf`, `.NaN`, `2026-12-14`, `1:20`, `0b101`, `=` and `<<` are written double-quoted, as design-doc §5.4 asks
---
## Why
`readsAsOtherThanText` misses the YAML 1.2 core-schema floats `.inf` and
`.nan` in any case, and YAML 1.1 forms: dates, base-60 numbers, `0b`
binary, `=` and `<<`. `nimject add .inf` writes `title: .inf`, which a
YAML 1.2 reader loads as a float. nimject reads its own files fine. Found
in a codebase review.

## Sketch
Extend `readsAsOtherThanText` to cover those forms, with a test per form.
