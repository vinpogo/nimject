# nimject

Tasks for coding agents, kept as Markdown files in the repository they
concern.

Agents leave todos unfinished, and conversations turn up work nobody does
right away. nimject keeps that work in `.tasks/`, one Markdown file per
task. It survives the session, travels with the branch and is read by the
next agent. A task is closed by deleting its file in the commit that
finishes the work, so git history is the record of what was done.

Most of nimject is used by agents, not people. Beyond storing tasks, it is
built for two things:

- **Reconcile**: gather the commits that may have solved an open task as a
  side effect of other work, so an agent can judge it. Working now.
- **Capture**: file a Claude Code session's todos as tasks, without the
  agent having to remember them. The Claude Code plugin files each todo as
  the agent creates it, and runs `harvest` on the transcript when a session
  ends or is compacted.

nimject decides nothing that needs judgment: it stores, lists, checks and
collects evidence, and the agent judges. It makes no network calls, needs
no configuration, and never commits.

[design-doc.md](./design-doc.md) is the full contract: file format,
commands, invariants.

## Install

nimject is a single static binary. It needs `git` on the `PATH` and works
inside a git repository only.

- **npm**: `npx @vingy/nimject`, or install `@vingy/nimject` globally.
- **Nix**: `nix run github:vinpogo/nimject`, or add the flake's
  `overlays.default` or `packages.<system>.default`.
- **A binary**: download the one for your platform (Linux, macOS, Windows)
  from the [releases](https://github.com/vinpogo/nimject/releases).
- **From source**: clone the repository, then

  ```sh
  nix develop          # or `direnv allow`: nim, nimble, nph, nimver, just
  just setup           # fetch the locked dependencies
  just build           # ./nimject
  ```

## A task file

```markdown
---
id: 58phk
title: Retry on 429 in the sync client
status: open
created: 2026-12-15T08:16:01Z
updated: 2026-12-15T08:16:01Z
source: conversation
related:
  - src/sync.nim
done_when:
  - the client retries a 429 with backoff
  - a test covers it
---
## Why
Came up while fixing auth; deferred.
```

- The file is `.tasks/<id>-<slug>.md`. The id is 5 random characters, so
  tasks created on different branches don't collide. Any unique prefix of
  at least 2 characters works wherever a command takes an id.
- `status` is `open`, `active` or `suspected` (may be done, with evidence).
  There is no `done`: a done task has no file.
- `related` lists the paths or globs the work concerns; `reconcile` looks
  for commits that touch them. `done_when` says what makes the task done.
- The body is free Markdown. By convention it uses `## Why`, `## Sketch`
  and `## Open questions` where they apply.

## Commands

Every command accepts `--dry-run` (say on stderr what would change, change
nothing). Commands that print data accept `--json` (one JSON document on
stdout). `nimject help` and `nimject <command> --help` list the rest.

| Command | Does |
|---|---|
| `init` | create `.tasks/` at the repository root |
| `add <title>`, `add -` | create an open task, from a title or a whole task on stdin; prints its id |
| `list [--status <s>]` | the tasks, newest first |
| `show <id>` | one task file, as it is; for a closed task, as it was and the commit that closed it |
| `start <id>` | `open` or `suspected` → `active` |
| `suspect <id> --commit <rev> --reason <text>` | → `suspected`, recording the evidence |
| `reopen <id>` | → `open`, dropping the evidence |
| `done <id>`, `drop <id>` | close the task: delete its file |
| `lint [--fix]` | check every file in `.tasks/`; `--fix` rewrites tasks in canonical form |
| `harvest --transcript <path>` | file a Claude Code session's unfinished todos as open tasks, each once |
| `reconcile` | for every task, the commits since it was created that touch its `related` paths |
| `hook` | what the Claude Code plugin's hooks run; reads the hook's input on stdin |

A session in a fresh repository:

```console
$ nimject init
Created the task directory at .tasks
$ nimject add "Write the changelog"
ksae0
$ nimject add - <<'EOF'
---
title: Retry on 429 in the sync client
source: conversation
related:
  - src/sync.nim
done_when:
  - the client retries a 429 with backoff
  - a test covers it
---
## Why
Came up while fixing auth; deferred.
EOF
58phk
$ nimject list
58phk  open       Retry on 429 in the sync client
ksae0  open       Write the changelog
$ nimject start ks
ksae0: open → active
```

After a commit that touches `src/sync.nim`, `reconcile` shows it next to the
task:

```console
$ nimject reconcile
58phk open  Retry on 429 in the sync client
  .tasks/58phk-retry-on-429-in-the-sync-client.md, created 2026-12-15T08:16:01Z
  related: src/sync.nim
  done when: the client retries a 429 with backoff
  done when: a test covers it
  2 commits since created:
    1c4a417 2026-12-15T08:16:08Z  fix: retry on 429 with backoff  (+2 -1 in 1 file)
      src/sync.nim +2 -1
    4179770 2026-12-15T08:16:01Z  feat: sync client  (+1 -0 in 1 file)
      src/sync.nim +1 -0

Without related paths, judge by title:
  ksae0 active  Write the changelog
$ nimject suspect 58 --commit 1c4a417 --reason "retry loop added in sync()"
58phk: open → suspected
$ nimject done 58 --dry-run
would delete .tasks/58phk-retry-on-429-in-the-sync-client.md
58phk: done, deleted .tasks/58phk-retry-on-429-in-the-sync-client.md; commit the deletion with the work
dry run: nothing was written or deleted
$ nimject done 58
58phk: done, deleted .tasks/58phk-retry-on-429-in-the-sync-client.md; commit the deletion with the work
$ nimject list --json
[{"id":"ksae0","title":"Write the changelog","status":"active","created":"2026-12-15T08:16:01Z","updated":"2026-12-15T08:16:08Z","source":"manual","origin":null,"related":[],"done_when":[],"evidence":[],"body":"","path":".tasks/ksae0-write-the-changelog.md"}]
$ nimject lint
.tasks/notes.md: not named like a task, <id>-<slug>.md
```

`lint` exits with `2` while it finds problems; every other failure exits
with `1`.

## Using it with Claude Code

This repository is a Claude Code plugin marketplace. Install the plugin
once, with `nimject` on your `PATH`; the plugin's version names the nimject
release it needs, or a newer one:

```sh
claude plugin marketplace add vinpogo/nimject
claude plugin install nimject@nimject
```

It stays quiet in repositories without `.tasks/`. In one with it:

- **A skill**, `/nimject:tasks`, teaches the agent to pick tasks, file work
  it doesn't do now, reconcile, and close a task in the commit that
  finishes it. Claude loads it by itself in a repository with tasks.
- **At session start** the agent is told how many tasks there are, e.g.
  ``nimject: 3 tasks in .tasks: 2 open, 1 active. `nimject list` lists
  them.``
- **As the agent works**, each todo it creates becomes a task, `active`
  while it is in progress, and goes away once the todo is completed or
  deleted, unless someone changed the task file meanwhile.
- **When a session ends or is compacted**, `harvest` files the session's
  unfinished todos that are not tasks yet.

Both need Claude Code's todo tools, which it offers by default only on
older models. On current models turn them on, for example in
`~/.claude/settings.json`, or for everyone in a repository in its
`.claude/settings.json`:

```json
{ "env": { "CLAUDE_CODE_ENABLE_TODO_TOOLS": "1" } }
```

Until you do, the session start tells the agent to file the work it leaves
undone with `nimject add` if it has no todo tool. That catches less: work
the agent planned but had not filed is lost when the session ends in the
middle of a turn.

Since todos are filed as they change, a session that ends without its
hooks running (SIGKILL, a crash, a Delta thread archived) still leaves its
undone todos as tasks. For todos the plugin did not see, run
`nimject harvest --transcript <path>` on the session's transcript in
`~/.claude/projects/`.
[design-doc.md §10](./design-doc.md#10-agent-integration) has the details.

For other agents, or without the plugin, tell the agent in the repository's
`CLAUDE.md` or `AGENTS.md`:

```markdown
## Tasks

Open work lives in `.tasks/`, managed with `nimject` (see its README).

- Before starting, run `nimject list` and pick a task rather than inventing
  work. Run `nimject start <id>` on the task you work on.
- Work that comes up and isn't done now becomes a task, not a TODO comment:
  `nimject add -` with frontmatter (title, related, done_when) and a body
  saying why.
- Close a task with `nimject done <id>` and commit the deletion **in the
  commit that finishes the work**. Use `nimject drop <id>` for work that
  won't be done.
- Now and then, run `nimject reconcile`, read the commits it lists, and move
  tasks that look solved with `nimject suspect <id> --commit <rev> --reason
  <why>`, never straight to `done`. A person or agent confirms with
  `done`.
```

A closed task is still there in git history. `nimject show` falls back to
it when no open task matches, printing the file as it was and the commit
that closed it:

```sh
nimject show 58phk
```

## License

GPL-3.0-or-later. See [LICENSE](./LICENSE).
