---
id: f95be
title: Clean up capture records of sessions long over
status: open
created: 2026-12-15T17:58:00Z
updated: 2026-12-15T17:58:00Z
source: conversation
related:
  - src/commands/capture.nim
done_when:
  - records in the git directory of todos that were never completed do not pile up without bound
---
## Why
Capture (design-doc §8.4) keeps a record per todo under
`<git dir>/nimject/todos/<session>/` and deletes it when the todo is
completed or deleted, or its task file changed. A todo a session never
finished leaves its record, and its session directory, behind for good.
They are small, but every such session adds some.

## Sketch
Drop a record once its task file is gone or changed, at `SessionStart`, or
drop session directories untouched for long.
