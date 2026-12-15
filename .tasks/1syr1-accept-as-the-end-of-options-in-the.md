---
id: 1syr1
title: Accept -- as the end of options in the command-line parser
status: open
created: 2026-12-15T17:05:15Z
updated: 2026-12-15T17:05:15Z
source: conversation
related:
  - src/cli.nim
done_when:
  - "`nimject add -- \"-v flag ignored\"` creates a task titled `-v flag ignored`"
---
## Why
`cli.nim` takes every word starting with `-` (other than `-`) as an option
and has no end-of-options marker. `nimject add "-v flag ignored"` fails
with `unknown option`, and so does `nimject add -- "-v flag ignored"`
(`unknown option '--'`). The only way round it is `add -`. Found in a
codebase review.

## Sketch
Treat every word after `--` as an argument. It is generic, so it belongs
in the shared parser.
