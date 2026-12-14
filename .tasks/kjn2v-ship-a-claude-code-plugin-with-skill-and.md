---
id: kjn2v
title: Ship a Claude Code plugin with skill and hooks
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T20:02:41Z
source: conversation
done_when:
  - a skill teaches filing, reconciling and closing tasks
  - a hook runs harvest at session end and before compaction, not at Stop (§10)
  - a hook reports the open task count at session start
  - the three open questions below are answered, and the answers are in design-doc §10
---
## Why
The point of nimject: agents use it without being reminded.

## Sketch
What Claude Code hands a hook (code.claude.com/docs/en/hooks), as JSON on
stdin:
- Every event: `session_id`, `transcript_path`, `cwd` (follows the agent
  into a worktree), `hook_event_name`, `permission_mode`; `agent_id` and
  `agent_type` inside a subagent. `CLAUDE_PROJECT_DIR` is the directory the
  session started in, not the worktree: use `cwd` to find the task
  directory.
- `SessionStart`: `source` is startup, resume, clear, compact or fork.
  Its stdout reaches the agent: the place for "N tasks open".
- `PreCompact`: `trigger` is manual or auto. `SessionEnd`: `reason` is
  clear, resume, logout, prompt_input_exit or other; no decision control.
- `Stop`/`SubagentStop`: `last_assistant_message`; `SubagentStop` adds
  `agent_transcript_path`, the subagent's own transcript.
- `TaskCreated`/`TaskCompleted` exist too (`task_id`, `task_subject`,
  optional `task_description`), but there is no event for a task left open.
- The transcript is written asynchronously and can lag when a hook fires,
  hence SessionEnd and PreCompact, not Stop.

## Open questions
Check these before building the hooks; each can leave todos unharvested.
- A session that crashes or is killed probably fires no `SessionEnd`, so
  its todos are never harvested. Would a `SessionStart` hook that harvests
  the previous session's transcript cover it, and how would it find that
  transcript?
- Do sessions run through the Agent SDK fire `SessionStart` and
  `SessionEnd`? A search result said the Python SDK doesn't support them;
  the TypeScript SDK, and Delta, which runs Claude Code through its SDK, are
  unchecked. If `SessionEnd` never fires there, harvest only runs at
  compaction.
- Is the transcript completely written when `SessionEnd` fires? The docs
  promise nothing. Harvest skips a cut-off last line, but it cannot see
  calls that were never written. Test it: end a session right after a
  `TaskUpdate` and check the transcript from the hook.
