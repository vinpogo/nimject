---
id: wk1nt
title: Let test runs from several worktrees run at the same time
status: open
created: 2026-12-15T17:08:51Z
updated: 2026-12-15T17:08:51Z
source: conversation
related:
  - tests/support.nim
done_when:
  - two `just ci` runs started at once from different worktrees both pass without setting `NIMJECT_TEST_DIR`
---
## Why
Every run puts its throwaway repositories under `<temp>/nimject-tests`
unless `NIMJECT_TEST_DIR` is set, so two worktrees running `just ci` at the
same time step on each other's files. It happened with parallel subthreads.

## Sketch
Default to a directory unique to the run (pid or random suffix) under the
temp directory, or one per worktree.
