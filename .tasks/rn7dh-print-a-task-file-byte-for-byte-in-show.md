---
id: rn7dh
title: Print a task file byte for byte in show
status: open
created: 2026-12-15T17:05:14Z
updated: 2026-12-15T17:05:14Z
source: conversation
related:
  - src/commands/show.nim
  - tests/test_show.nim
done_when:
  - "`nimject show` prints an open or closed task file exactly as stored, with several trailing newlines and with none"
---
## Why
`fileText` in `show.nim` calls `removeSuffix('\n')`, which in Nim strips
every trailing newline, and `say` adds one back. A body ending `body\n\n\n`
comes out as `body\n`; a file without a final newline gains one. The
end-to-end test only covers a single trailing newline. Found in a codebase
review.

## Sketch
An output effect that writes text as-is, or strip at most one `\n`. Test
with several trailing newlines and with none, for open and closed tasks.
