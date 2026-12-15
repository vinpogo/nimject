---
id: s97c0
title: Cut an overlong first word in the slug instead of falling back to task
status: open
created: 2026-12-15T17:05:15Z
updated: 2026-12-15T17:05:15Z
source: conversation
related:
  - src/core/ids.nim
done_when:
  - a title whose first word is over 40 characters gets a slug from that word, cut to 40; `task` remains only for titles without ASCII letters or digits (design-doc §5.1)
---
## Why
`add "Pneumonoultramicroscopicsilicovolcanoconiosis-check is flaky"`
creates `<id>-task.md`. §5.1 allows the `task` fallback only when the title
has no ASCII letters or digits. Found in a codebase review.

## Sketch
Cut the first word to 40 characters instead of dropping it.
