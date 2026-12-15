---
id: y6x97
title: Capture work when Claude Code offers no todo tools
status: open
created: 2026-12-15T14:50:14Z
updated: 2026-12-15T14:50:14Z
source: conversation
related:
  - plugin/skills/tasks/SKILL.md
  - src/commands/hook.nim
done_when:
  - a session on a current model, without CLAUDE_CODE_ENABLE_TODO_TOOLS, still gets its deferred work filed, or the plugin tells the user why it cannot
  - design-doc §10.2 says what happens
---
## Why
Since Claude Code 2.1.268 the task tools (TaskCreate/TaskUpdate) are on by
default only on Opus 4.7, Sonnet 4.6, Haiku 4.5 and earlier. On current
models a session leaves no todos unless the user sets
`CLAUDE_CODE_ENABLE_TODO_TOOLS=1` (verified with `claude -p` and the
TypeScript SDK, December 2026). Then the SessionEnd/PreCompact hooks harvest
nothing, and capture rests on the skill alone. A plugin cannot set the
variable (no `env` in a plugin); the README tells users to.

## Open questions
- Can the SessionStart hook tell that the session has no todo tools, and say
  so once, to the user or the agent?
- Should the skill ask the agent to file deferred work by hand at the end of
  a session when it has no todo list?
