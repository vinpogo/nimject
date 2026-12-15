---
description: Keep a repository's open work in its .tasks/ directory with the nimject CLI. Use in any repository with a .tasks/ directory, or when a session starts with a "nimject:" line, before picking work, when work comes up that will not be done now, and when finishing or committing work.
when_to_use: Picking what to work on, deferring something, leaving a TODO, finishing a task, committing, or checking whether old tasks were solved by other work.
allowed-tools: Bash(nimject *)
---

# Tasks with nimject

This repository keeps its open work as Markdown files in `.tasks/`, one file
per task, managed with the `nimject` command. A task is open while its file
exists and closed by deleting the file in the commit that finishes the work.
nimject never commits: you do.

## Before you start

- `nimject list` shows the tasks, newest first; `nimject show <id>` one of
  them. Any unique prefix of an id of 2 or more characters works.
- Pick a task rather than inventing work. Mark the one you work on:
  `nimject start <id>`.

## File work that is not done now

Work that comes up and is not done in this session becomes a task, not a
TODO comment and not a note in your reply. File it as a whole task on stdin:

```sh
nimject add - <<'EOF'
---
title: Retry on 429 in the sync client
source: conversation
related:
  - src/sync/client.ts
done_when:
  - the client retries a 429 with backoff
  - a test covers it
---
## Why
Came up while fixing auth; deferred.
EOF
```

- `title`: one line saying what to do.
- `related`: the paths or globs the work concerns, from the repository root.
  `reconcile` uses them to find commits that may have solved the task.
- `done_when`: the checks that make it done, one per item.
- The body: `## Why`, then `## Sketch` and `## Open questions` where they
  apply. Write what the next agent needs, who will not have this session.
- `source: conversation` for work that came up while talking; leave it out
  for work the user asked you to file.

The todos of your own todo list are filed by themselves as you create them
(tasks with `source: harvest`): `active` while in progress, and removed when
you mark the todo completed or delete it. Do not file a todo by hand as
well, and do not close or edit the task of a todo you are still working on:
finish with the todo instead. A task you change by hand is no longer kept
in step with its todo; close it yourself with its work.

Without a todo tool (neither TaskCreate nor TodoWrite among your tools),
nothing is filed for you. Before you end a turn that leaves work of the
session undone, file that work with `nimject add`, unless the user is about
to answer and you will go on with it. Close it with that work if you do it
after all.

## Close a task in the commit that finishes it

- `nimject done <id>` when the work is done, `nimject drop <id>` when it
  will not be done. Either deletes the task's file.
- Commit the deletion **together with the work**, never on its own. The
  commit is the task's record: its message says what was done, or for a
  dropped task, why not. `nimject show <id>` still finds a closed task there.
- Only close what the `done_when` items say is done. When some remain, keep
  the task open and update its body with what is left.

## Reconcile

Work done for one task can solve another as a side effect. Now and then,
and before picking work in a repository with many tasks:

1. `nimject reconcile` (or `--json`) lists, for every task with `related`
   paths, the commits since it was created that touch them.
2. Read the commits that matter (`git show <commit>`) and judge each task
   against its `done_when`.
3. For a task that looks solved: `nimject suspect <id> --commit <rev>
   --reason "<why, one line>"`. Never close it straight away; a person or an
   agent who checks confirms it with `done`, or sends it back with
   `nimject reopen <id>`.

## Keep the files valid

- Change status with the commands (`start`, `suspect`, `reopen`, `done`,
  `drop`), not by editing the frontmatter. Editing the body by hand is fine.
- `nimject lint` checks every task file; `nimject lint --fix` rewrites them
  in canonical form. Run it before committing changes to `.tasks/`.
- `--dry-run` on any command says what it would change and changes nothing.
