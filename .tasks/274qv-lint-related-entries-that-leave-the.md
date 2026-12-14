---
id: 274qv
title: Lint related entries that leave the repository
status: open
created: 2026-12-14T19:59:06Z
updated: 2026-12-14T19:59:06Z
source: conversation
related:
  - src/core/task.nim
done_when:
  - "`lint` reports every `related` entry that `leavesRepository` refuses (design-doc §5.2)"
---
## Why
Git accepts such entries silently and matches nothing, so they read as "no commits since created". `reconcile` refuses them per task; `lint` should catch them before that.
