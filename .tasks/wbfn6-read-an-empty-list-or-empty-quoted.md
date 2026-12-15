---
id: wbfn6
title: Read an empty list or empty quoted string as an absent optional key
status: open
created: 2026-12-15T17:05:15Z
updated: 2026-12-15T17:05:15Z
source: conversation
related:
  - src/core/taskformat.nim
done_when:
  - "a task file with `origin: []` or `origin: \"\"` reads as one without `origin`, as design-doc §5.2 says"
---
## Why
`frontmatterOf` drops an optional key only when its value is a null
scalar. `origin: []` makes `lint` report `origin: must be text, not a
list` and `list` skip the task; `origin: ""` fails with `must not be
empty`. Found in a codebase review.

## Sketch
Treat an empty sequence and an empty quoted string as absent for optional
keys; add both to the "empty optional keys are absent" test.
