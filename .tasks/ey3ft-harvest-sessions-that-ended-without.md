---
id: ey3ft
title: Harvest sessions that ended without SessionEnd
status: open
created: 2026-12-15T14:50:14Z
updated: 2026-12-15T14:50:14Z
source: conversation
related:
  - src/commands/hook.nim
  - src/commands/harvest.nim
done_when:
  - todos of a Claude Code session killed with SIGKILL or crashed get filed without a person running harvest by hand, or design-doc §10.2 says why not
---
## Why
`SessionEnd` does not fire when Claude Code is killed with SIGKILL
(tested; presumably also on a crash). Such a session's todos are filed only
if it is resumed and ends or compacts again, or by `nimject harvest
--transcript` by hand. See design-doc §10.2.

## Sketch
At `SessionStart` (source `startup`) the previous sessions' transcripts are
the other `*.jsonl` files in the directory of `transcript_path`. Harvest is
idempotent by origin, so reading them again is safe, except for a session
still running in another terminal: its in-progress todos would be filed
while it works on them.

## Open questions
- Is there a reliable sign that a session is over: a lock, a process,
  Claude Code's own session list?
- Is a transcript untouched for a long time a good enough sign, and how long?
