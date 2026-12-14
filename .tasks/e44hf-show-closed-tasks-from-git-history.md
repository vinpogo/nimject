---
id: e44hf
title: Show closed tasks from git history
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T17:11:43Z
source: conversation
related:
  - src/gitutils.nim
done_when:
  - "`show <id>` of a deleted task prints its last content and the commit that deleted it"
---
## Why
Closing deletes the file (§6), so history is the only record.

## Sketch
`git log --diff-filter=D` over the task directory, then the file from the commit's parent.
