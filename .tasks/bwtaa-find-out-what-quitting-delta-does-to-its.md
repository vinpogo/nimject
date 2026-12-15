---
id: bwtaa
title: Find out what quitting Delta does to its Claude Code sessions
status: open
created: 2026-12-15T17:58:00Z
updated: 2026-12-15T17:58:00Z
source: conversation
related:
  - design-doc.md
done_when:
  - design-doc §10.2 says whether SessionEnd fires for Delta's sessions when Delta quits
---
## Why
Delta runs every thread's Claude Code through one claude-agent-acp process,
in its own process group with all the sessions. If quitting Delta stops
only the adapter, the sessions see their stdin close and `SessionEnd`
fires; if it kills the whole group with SIGKILL, it does not. Delta's log
says `timed out waiting on app_will_quit` on every quit. Capture (§8.4)
makes this matter less, but §10.2 says it was not tested.

## Sketch
Only the maintainer can quit Delta. Make a throwaway git repository with a
project `.claude/settings.json` whose `SessionStart` and `SessionEnd` hooks
append the event, `reason` and time to a file; add it to Delta, start a
thread there and send one prompt; quit Delta; read the file.
