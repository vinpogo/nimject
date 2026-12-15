---
id: edan2
title: Keep harvest from filing again a task closed but not committed
status: open
created: 2026-12-15T17:58:00Z
updated: 2026-12-15T17:58:00Z
source: conversation
related:
  - src/commands/harvest.nim
  - src/commands/capture.nim
done_when:
  - a harvest does not file a todo whose task was deleted from the task directory and not committed yet
---
## Why
Harvest skips a todo while its task is open or once a commit deleted it
(design-doc §8.2). A task closed with `nimject done` and not committed yet
is neither, so a `SessionEnd` or `PreCompact` harvest files it again. With
capture (§8.4) a todo usually has a task file from its creation, so closing
that file by hand before the session ends is likely: an agent that runs
`nimject done` and ends the session before committing gets the task back.

## Open questions
- Is the record capture keeps in the git directory enough to tell, or does
  harvest need to look at the working tree against HEAD?
