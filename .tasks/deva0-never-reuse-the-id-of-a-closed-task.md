---
id: deva0
title: Never reuse the id of a closed task
status: open
created: 2026-12-15T08:19:23Z
updated: 2026-12-15T08:19:23Z
source: conversation
related:
  - src/commands/add.nim
  - src/core/ids.nim
done_when:
  - "`add` draws no id that a closed task had (design-doc §5.1)"
  - "`show <id>` of a closed task stays unambiguous"
---
## Why
`add` avoids only the ids of files in the task directory. Once a task is
closed its file is gone, so its id can be drawn again, and `show <id>` then
finds the open task while the closed one with the same id is only reachable
through git (`show` prefers open tasks, and an id closed twice shows its
latest closing).

## Sketch
Collect the ids of closed tasks from the task directory's deletions in git
history (the same `git log --diff-filter=D` `show` uses) and add them to the
taken ids. Costs one `git log` per `add`.

## Open questions
- Is one `git log` per `add` acceptable on large histories, or should it be
  limited (only the task directory's history is read, so it is likely small)?
