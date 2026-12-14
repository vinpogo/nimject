---
id: ft9ad
title: Add tasks with nimject add
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T17:11:43Z
source: conversation
done_when:
  - "`add <title>` creates an open task with a fresh id and prints the id"
  - "`add -` reads a task from stdin as in §7"
  - a new id never collides with an existing task file
---
## Why
Once `add` exists, new tasks for nimject are filed with it instead of by hand.
