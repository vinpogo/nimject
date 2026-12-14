---
id: y1hqs
title: Harvest TodoWrite todos from older transcripts
status: open
created: 2026-12-14T19:55:48Z
updated: 2026-12-14T19:55:48Z
source: conversation
related:
  - design-doc.md
done_when:
  - design-doc §8 describes the TodoWrite shape, checked against a real transcript
  - "`harvest` files unfinished TodoWrite todos with a stable origin"
---
## Why
Claude Code before 2.1.268, and sessions with `CLAUDE_CODE_ENABLE_TASKS=0`,
record todos with `TodoWrite` instead of the task tools (design-doc §8.3).
Only worth doing if such sessions matter.

## Open questions
- No transcript on the development machine has a `TodoWrite` call, so its
  shape is unchecked. As far as known, each call carries the whole list
  (`todos: [{content, status, activeForm}]`), with no ids: how to build an
  origin that survives a todo's text changing?
