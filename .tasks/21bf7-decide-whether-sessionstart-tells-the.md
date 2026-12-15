---
id: 21bf7
title: Decide whether SessionStart tells the user to turn on the todo tools
status: open
created: 2026-12-15T17:06:39Z
updated: 2026-12-15T17:06:39Z
source: conversation
related:
  - src/commands/hook.nim
  - design-doc.md
done_when:
  - the maintainer has decided, and design-doc §10.2 says what the user is told, if anything
---
## Why
Without `CLAUDE_CODE_ENABLE_TODO_TOOLS` the `SessionStart` line asks an agent
without todo tools to file undone work by hand (design-doc §10.2). Work an
agent planned but had not filed is still lost when the session ends in the
middle of a turn; only the variable closes that gap. The hook could also
tell the user, with a `systemMessage` in JSON output, as Claude Code's
hooks reference describes it.

## Open questions
- Is a notice at every session start worth it? The hook cannot tell whether
  the session has the tools (older models, `--allowedTools`, background and
  cloud sessions have them without the variable), so it would show there
  too. Setting the variable silences it and changes nothing on models that
  already have the tools, but costs context for users who chose not to have
  them.
