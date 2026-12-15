---
id: kvh47
title: Show init's path relative to the repository root
status: open
created: 2026-12-15T08:16:54Z
updated: 2026-12-15T08:16:54Z
source: conversation
related:
  - src/commands/init.nim
done_when:
  - "`init` names the task directory relative to the repository root, as every other command names paths"
---
## Why
`init` prints `Created the task directory at /home/…/project/.tasks`, an
absolute path, while `list --json`, `done`, `lint`, `reconcile` and
`--dry-run` all name paths relative to the repository root. Found while
writing the README.
