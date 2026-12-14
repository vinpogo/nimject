---
id: yef4n
title: Harvest unfinished todos from transcripts
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T19:54:47Z
source: conversation
related:
  - design-doc.md
  - tests/fixtures/claude-code-tasks.jsonl
done_when:
  - "`harvest --transcript <path>` files every unfinished todo of the latest list (§8)"
  - "tests/fixtures/claude-code-tasks.jsonl yields exactly the two tasks its README names"
  - running it twice files nothing new, also after the task was closed
---
## Why
Agents end sessions with todos still open; harvest keeps them.

## Sketch
Facts from task m84ms (design-doc §8 has the contract):
- Todos come from `TaskCreate`/`TaskUpdate` tool calls, not `TodoWrite`
  (no transcript on the development machine has a single `TodoWrite`).
  The list is incremental: replay the calls in order.
- The id of a created todo comes from its result: `toolUseResult.task.id`,
  or the text `Task #<id> created successfully: …` when a copy of the
  record has no `toolUseResult`.
- Skip results with `is_error: true`: real transcripts have updates that
  failed (a read-only file system), and the todo kept its old status.
- The same call shows up twice in one real transcript, the copy with fewer
  keys: count calls by `tool_use` id.
- `origin` = `claude-code:<tool_use id of the TaskCreate>`; per-session ids
  (`1`, `2`, …) are not unique across sessions.
- Finding a closed task's origin needs the task directory's history, e.g.
  `git log -S'claude-code:toolu_…' -- .tasks` (pickaxe), or a scan of the
  deleted files.
- Hooks get `transcript_path`, `session_id` and `cwd` as JSON on stdin; a
  `--hook` mode reading that JSON would save the plugin a wrapper (task kjn2v).
