---
id: jpe04
title: Look up the repository root once in hook's SessionStart
status: open
created: 2026-12-15T15:17:25Z
updated: 2026-12-15T15:17:25Z
source: conversation
related:
  - src/commands/hook.nim
  - src/store.nim
done_when:
  - "`hook` on SessionStart runs `git rev-parse --show-toplevel` once, not twice"
---
## Why
`cmdHook` finds the task directory with `taskDirOf(input.cwd)`, which looks
up the repository root, then calls `findRepoRoot(input.cwd)` again only to
name the task directory relative to it. That is a second `git` process on
every session start, a few milliseconds each time. Found while reviewing the
plugin.

## Sketch
Let `taskDirOf` return the root it found along with the task directory, or
have `hook` call `repoRootOf` once and find the task directory from it.
