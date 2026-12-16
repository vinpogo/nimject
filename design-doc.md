# nimject design

This document is the contract: what a user, an agent, a task file or a
re-implementer can observe. It names no modules, symbols or tuned values.

## 1. Purpose

Agents leave work unfinished, and conversations turn up work nobody does
right away. nimject keeps that work as Markdown files in the repository it
concerns, so it survives the session, travels with the branch and is read
by the next agent.

Most of nimject is used by agents, not people. Two things set it apart from
a plain issue tracker:

- **Capture.** Unfinished todos are collected from an agent's transcript
  without the agent having to remember them.
- **Reconcile.** nimject gathers the evidence that a task may have been
  solved as a side effect of other work, so an agent can judge it.

nimject decides nothing that needs judgment. It stores, lists, validates
and collects evidence; the calling agent judges.

## 2. Non-goals

- No UI, server, board or MCP server.
- No LLM calls and no network access.
- No writes to git history: nimject never stages, commits or pushes.
- No configuration file.
- No assignees, milestones, priorities or dependencies between tasks (for
  now).

## 3. Terms

- **Task directory**: `.tasks/` at the root of a repository.
- **Task**: one Markdown file in the task directory.
- **Open task**: a task whose file exists. A task is **closed** by deleting
  its file.
- **Agent**: whatever runs nimject: usually a coding agent, sometimes a
  person.

## 4. Repository layout

- nimject works inside a git repository only; elsewhere every command
  fails.
- The task directory is the nearest `.tasks/` found walking up from the
  working directory, stopping at the root of the git repository. `init`
  creates it at that root, with an empty `.gitkeep` so that git keeps it
  while it holds no tasks. Running `init` again changes nothing.
- The task directory is flat and holds task files only. Dotfiles, such as
  `.gitkeep`, are ignored by every command. Anything else not named like a
  task (§5.1), directories and links included, is ignored by every command
  except `lint`, which reports it.
- The task directory is meant to be committed.

## 5. Task files

### 5.1 Name and id

- A file is named `<id>-<slug>.md`.
- `<id>` is 5 characters from the alphabet
  `0123456789abcdefghjkmnpqrstvwxyz` (Crockford base32, lowercase), chosen
  at random when the task is created, never one a file in the task
  directory already starts with, and never one a closed task had, so that an
  id names one task for good (§7, `show`). Random ids let tasks created on
  different branches merge without colliding.
- `<slug>` is lowercase ASCII words joined by `-`, taken from the title
  when the task is created, at most 40 characters; `task` when the title has
  no ASCII letters or digits. It only makes listings
  readable: it is never rewritten when the title changes, and nimject never
  looks a task up by it.
- Wherever a command takes an id, a unique prefix of at least 2 characters
  also works. An ambiguous prefix is an error that lists the candidates.

### 5.2 Frontmatter

A task file begins with YAML frontmatter between `---` lines, followed by
the body.

```markdown
---
id: k7m2q
title: Retry on 429 in sync client
status: open
created: 2026-12-14T13:02:11Z
updated: 2026-12-14T13:02:11Z
source: harvest
origin: claude-code:3f2a…/7c1e
related:
  - src/sync/client.ts
done_when:
  - client retries 429 with backoff
  - covered by a test
---
## Why
…
```

| Key | Required | Value |
|---|---|---|
| `id` | yes | the id; must match the file name |
| `title` | yes | one line, not empty |
| `status` | yes | `open`, `active` or `suspected` (§6) |
| `created` | yes | UTC timestamp, `YYYY-MM-DDTHH:MM:SSZ` |
| `updated` | yes | UTC timestamp; set by every command that changes the file |
| `source` | yes | `manual`, `conversation`, `harvest` or `import` |
| `origin` | no | where the task came from, as the source recorded it (§8) |
| `related` | no | repository-relative paths or globs the work concerns |
| `done_when` | no | the checks that make the task done, one per item |
| `evidence` | when `suspected` | why it may be done: a list of `{commit, reason}` |

`related` entries are paths from the repository root, or globs: `*`, `?`
and `[…]` match within one directory, `**` across directories. A directory
stands for everything in it. An absolute path or a `..` segment is not
allowed: `add` refuses it, `lint` reports it, and `reconcile` reports such
a task instead of reading its history. Other commands read such a task as
usual.

Every value is text, also where YAML would read a number or a boolean
(`id: 00123`, `title: yes`). Single values and list items are one line, with
surrounding whitespace dropped. An optional key with an empty value (`~`,
`[]`, nothing) is the same as leaving it out.

Unknown and duplicate keys are an error for `lint` and are refused by
commands that rewrite the file.

### 5.3 Body

The body is free Markdown and belongs to whoever writes it: nimject keeps
it byte for byte. By convention it uses the sections `## Why`, `## Sketch`
and `## Open questions`, as far as they apply; nimject does not enforce
them.

### 5.4 Canonical form

Every command that writes a task file writes it in canonical form: the keys
in the order of the table above, optional keys left out when empty, lists
in block style, values plain unless a YAML reader could take them for
something other than text (then double-quoted), LF line endings and one
newline before the body. Reading any valid YAML is lenient, so a task
edited by hand still parses. Writing a parsed task without changes gives
back its canonical form.

## 6. Lifecycle

| Move | From | To |
|---|---|---|
| `start` | `open`, `suspected` | `active` |
| `suspect` | any | `suspected`, adding evidence |
| `reopen` | `active`, `suspected` | `open` |
| `done`, `drop` | any | closed: the file is deleted |

Any other move is refused and changes nothing. Every move sets `updated`.
Evidence belongs to `suspected`: `suspect` adds to it, also on a task that
is suspected already, and `start` and `reopen` drop it.

- `open`: known, not being worked on.
- `active`: being worked on.
- `suspected`: may be done, with evidence, waiting for confirmation by a
  person or an agent. nimject never moves a task to `suspected` by itself;
  an agent does, after judging the evidence `reconcile` gathered.
- **Closing** a task, as `done` or `drop`, deletes its file. The commit that
  deletes it is the record: the task's last content is in its parent, and
  the commit's message says what happened. nimject finds closed tasks there
  (§7, `show`).

## 7. Command line

A file is always written whole: whoever reads a task file meanwhile, such
as another agent, sees it as it was or as it is now, never in part.

A word that starts with `-`, other than `-` itself, is an option. Every
word after `--` is an argument instead: `add -- "-v flag ignored"` files a
task titled `-v flag ignored`.

Every command accepts `--dry-run`, before or after its name, and then
changes nothing. What it would write, create or delete is said on stderr
instead, one line each: `would write <path> (<n> bytes)`, `would create
directory <path>`, `would delete <path>`, paths from the repository root.
A last line on stderr says `dry run: nothing was written or deleted`.
Stdout and the exit code are those of a real run, so whatever reads them
reads a dry run the same way; only an id `add` prints is drawn again by
the real run.

Commands that print data accept `--json`, which prints only JSON on stdout; warnings stay on stderr. A task
in JSON is an object with every key of §5.2, spelled as in the file, and
`body`: an absent `origin` is `null`, an absent list `[]`.

| Command | Does |
|---|---|
| `init` | create the task directory at the repository root |
| `add <title>` | create an open task; see below |
| `list [--status <s>]` | the open tasks, newest first; see below |
| `show <id>` | one task; for a closed task, its last content and the commit that closed it; see below |
| `start <id>` | move to `active` (§6) |
| `suspect <id> --commit <rev> --reason <text>` | move to `suspected`, adding evidence (§6) |
| `reopen <id>` | move to `open` (§6) |
| `done <id>` / `drop <id>` | close the task: delete its file (§6) |
| `lint [--fix]` | check every file in the task directory against §4 and §5; see below |
| `harvest --transcript <path>` | file the transcript's unfinished todos (§8) |
| `reconcile [--json]` | gather evidence for every open task (§9) |
| `hook` | run from a Claude Code hook: report the tasks, or harvest the session (§10) |

`add` takes the title as an argument, or a whole task from stdin with
`add -`: Markdown with frontmatter holding any of `title`, `related`,
`done_when`, `source` and `origin`, and a body; any other key is refused,
and so is a `related` entry that is not a path from the repository root
(§5.2).
`source` is `manual` unless given. nimject fills in `id`, `status`,
`created` and `updated`, and prints the new id. A refused task writes
nothing.

`list` prints one line per task: its id, its status and its title, newest
`created` first, tasks created at the same time by id. `--status` keeps the
tasks with that status, or with any of several separated by commas
(`--status active,suspected`). A file named like a task that does not read
as one is reported on stderr and left out; the others are still listed.
With nothing to list it says so.

`show` prints the task's file byte for byte, as it is on disk. When no open
task's id starts with the id or prefix given, `show` looks for a closed task
in git history instead: the latest commit HEAD contains, merges left out,
that deleted a file named like a task with such an id (a rename counts as
deleting the old name). It prints that file byte for byte as it was before
the commit, and on stderr one line `<id>: closed in <short hash> on <date>:
<subject>`, the commit's date in UTC. Open tasks come first: a prefix that
matches an open task never reaches history. Among closed tasks a prefix must
be unique too; an id closed more than once shows its latest closing.

With `--json`, `list` prints an array of tasks and `show` one task, each
with `path` added: its file, relative to the root of the repository (for a
closed task, the file it had). `show`'s object also has `closed`: `null` for
an open task, and for a closed one `{"commit", "date", "subject"}` with the
closing commit's full hash.

`start`, `suspect` and `reopen` write the task back to the file it was
read from, in canonical form, and print `<id>: <from> → <to>`. `suspect`
needs both options: `--commit` must name a commit of the repository, and
the evidence records that commit's full hash; `--reason` is one line.
`done` and `drop` print `<id>: done` (or `dropped`), the path of the file
deleted, relative to the repository root, and a reminder to commit the
deletion together with the work.

`lint` reports every problem it finds, one line each as `<path>: <problem>`,
the path relative to the repository root, sorted by path: a file that does
not read as a task (§5.2), anything not named like a task (§4), an id that
more than one file is named for, a `related` entry that is not a path from
the repository root (§5.2), one line for each, and a task that reads but is
not in canonical form (§5.4). Without problems it says so in one line. `--json`
prints one array of `{"path", "problem"}` objects, `[]` without problems.
`--fix` rewrites every task that reads but is not in canonical form, says
which it rewrote, and reports what remains; it is the only part of `lint`
that changes files. While any problem remains, `lint` exits with `2`.

`harvest` prints one line per task it files, `<id>  <title>`, in the order
the todos were created, and says on stderr when it files none. A relative
`--transcript` path is read from the working directory.

Exit codes: `0` success, `1` usage error or failure, `2` `lint` found
problems.

## 8. Harvest

`harvest` reads a Claude Code session transcript and files each todo of
the session's **latest** todo list that is not completed as a new open
task with `source: harvest`. While a session runs, the plugin's hooks keep
the same tasks in step with its todos, one todo call at a time (§8.4);
harvest at the end files what that missed.

### 8.1 The transcript

A transcript is a JSONL file, one record per line. Claude Code tracks an
agent's todos with its task tools (the default since Claude Code 2.1.268);
`harvest` reads those calls and nothing else:

- An assistant record's `message.content` holds `tool_use` blocks, each
  with an `id`, a `name` and an `input`. `TaskCreate` adds a todo: input
  `subject`, optional `description` and `activeForm`. `TaskUpdate` changes
  one: input `taskId`, and any of `status`, `subject` and `description`.
  A status is `pending`, `in_progress` or `completed`; `deleted` removes
  the todo.
- A user record's `message.content` holds the `tool_result` block that
  answers a call, matched by `tool_use_id`. The result of a `TaskCreate`
  carries the new todo's id, in the record's `toolUseResult.task.id` and in
  its text, `Task #<id> created successfully: …`. Ids count within one
  session.
- A result with `is_error: true` means the call did not take effect: a
  failed `TaskCreate` adds no todo, a failed `TaskUpdate` changes nothing.
  A call without a result is treated the same way.
- A transcript can record the same call, and its result, more than once,
  the copies with fewer keys. A call counts once, by its `tool_use` id.
- Records of any other kind, and lines that are not JSON (the last line
  may be cut short while the transcript is being written), are skipped.

The latest list is what replaying every call that counts, in transcript
order, leaves. Its todos with status `pending` or `in_progress` are
unfinished; each becomes a task with `title` from `subject`, its
whitespace, line breaks included, run together into single spaces, and the
body from `description`, without trailing whitespace or leading blank
lines. An update naming a todo that is not on the list, or a status other
than those above, changes nothing. A todo without a subject is not filed;
`harvest` says so on stderr.

### 8.2 Origin

- `origin` is `claude-code:` followed by the `tool_use` id of the
  `TaskCreate` call, e.g. `claude-code:toolu_01AbCd…`. That id is unique,
  and a resumed or forked session that repeats earlier records repeats it
  too, so the same todo keeps its origin in every transcript it shows up in.
- A todo is never filed twice: not while a task with its origin is open,
  not after that task was closed (found in the task directory's git
  history), and not after nimject filed it in this working copy, whatever
  became of its file since: a task closed and not committed yet stays
  closed. nimject keeps the origins it filed in the repository's git
  directory, never in the task directory, for as long as Claude Code keeps
  a session's transcript by default: until then the session can be
  resumed, and its todos with it.
- Running it twice over the same transcript files nothing new.

### 8.3 Not read

- Todos of older Claude Code versions, or of sessions run with
  `CLAUDE_CODE_ENABLE_TASKS=0`, which use the `TodoWrite` tool instead.
- A subagent's own transcript, unless it is the one given: each transcript
  is read on its own. A subagent's todos are on its session's list, though,
  and are filed while it runs (§8.4).
- The task files Claude Code keeps outside the transcript: their layout is
  not documented, and a hook is handed the transcript, not them.

### 8.4 While the session runs

`hook` (§10.1) on `PostToolUse` takes one todo call from the hook's input,
not from the transcript, which may lag: `session_id`, `tool_name`,
`tool_input`, `tool_response` and `tool_use_id`.

- `TaskCreate`: the todo, whose id is `tool_response.task.id`, is filed as
  harvest files it, from `tool_input`: an open task with the same title,
  body, `source` and `origin` (§8.1, §8.2), and its origin is kept as
  filed (§8.2). Not while a task with that origin is open. A todo without
  a subject is not filed; `hook` says so on stderr.
- `TaskUpdate` whose `tool_response.success` is true, to a todo filed this
  way in the same session (`tool_input.taskId`; todo ids count within a
  session, and a subagent's todos are on its session's list): status
  `in_progress` makes the task `active`, `pending` makes it `open` again; a
  subject replaces the title, on one line, and the file keeps its name; a
  description replaces the body. `updated` is the time of the run when
  anything changed. `completed` or `deleted` deletes the task file. An
  update with any other status changes nothing (§8.1).
- nimject changes a task file only while it is as nimject last wrote it
  for that todo. It keeps what it wrote, and where, in the repository's git
  directory, never in the task directory. A file changed since, by hand or
  by a command such as `start`, or gone, is no longer nimject's: it is left
  alone from then on, also when its todo is completed. What it kept for such
  a file is dropped at the latest when the next session starts (§10.1), so
  what it keeps grows with the open tasks it filed, not with every session.
- Any other tool, a call without its todo's id, and a todo nimject did not
  file in that session: nothing. `TodoWrite` is not read (§8.3).
- What it files or deletes is said on stderr; nothing goes to stdout.

Harvest still runs when a session compacts or ends (§10.1). Every task
filed here carries the origin harvest would give it, so harvest does not
file it again, and a todo whose file was deleted here was completed or
deleted, which harvest never files.

A task file can so stand for work the agent is still doing. A commit made
meanwhile commits it, and the commit that finishes the todo deletes it,
which closes it (§6).

## 9. Reconcile

`reconcile` changes nothing. For every open task with `related` entries it
reports the task and the commits since it was created that touch them:

- Commits are those HEAD contains, merges left out, committed at the
  task's `created` time or later (committer time, to the second), newest
  first.
- Each commit comes with its hash, its committer time as a UTC timestamp,
  its subject, and the files it changed that the task's `related` entries
  match, each with lines added and deleted (no counts for a binary file).
- Files in the task directory never count: a commit that only touches
  tasks is left out, and task files are left out of every commit's files.
- A task whose `related` entries are not all paths from the repository root
  (§5.2) is reported with the reason, and without commits.

Tasks without `related` are reported apart, by id, status and title: an
agent can still judge them against recent history, with less to go on.
Files in the task directory that do not read as tasks are warned about on
stderr.

With `--json` the report is one object:

```json
{
  "tasks": [
    {
      "task": { "…": "the task (§7), and its file's path from the root" },
      "commits": [
        {
          "commit": "<full hash>", "short": "<short hash>",
          "date": "2026-12-14T15:00:00Z", "subject": "fix: retry on 429",
          "added": 12, "deleted": 3,
          "files": [{ "path": "src/sync/client.ts", "added": 12, "deleted": 3 }]
        }
      ],
      "error": null
    }
  ],
  "without_related": [{ "…": "the task (§7), and its file's path" }]
}
```

`error` holds the reason when the task's history could not be read. A
binary file's `added` and `deleted` are `null`.

The agent then reads what it needs (`git show`), and moves the tasks it
judges solved to `suspected` with `suspect`, never straight to `done`.

## 10. Agent integration

nimject ships a Claude Code plugin in its repository, which is also a
plugin marketplace that lists it. The plugin needs `nimject` on the `PATH`,
of the release the plugin's version names or newer. The plugin carries the
version of the release it comes with, and only a release changes it, so an
installed plugin is updated when nimject is released, not with every commit.
It holds:

- a skill that teaches an agent when to file a task, how to write one, how
  to reconcile, and to close a task in the same commit that finishes the
  work;
- hooks that run `nimject hook` at the start of a session (`SessionStart`),
  after each `TaskCreate` and `TaskUpdate` call (`PostToolUse`), before
  compaction (`PreCompact`) and at the end of a session (`SessionEnd`).
  Harvest does not run after every turn (`Stop`): Claude Code writes the
  transcript asynchronously, so at `Stop` it may not yet hold the turn's
  last calls, and a todo completed in that turn would be filed as
  unfinished. Where the `nimject` on the `PATH` has no `hook` command, or
  there is none, the hooks fail with a line on stderr that says so and
  asks for the nimject release of the plugin's version.

### 10.1 `hook`

`hook` reads the input Claude Code hands a command hook, a JSON object on
stdin, and takes `hook_event_name`, `cwd` and `transcript_path` from it,
and on `PostToolUse` the keys §8.4 names; other keys are ignored. It works
from `cwd`, not from its own working directory: `cwd` follows the agent into
a worktree, while the hook starts in the directory the session started in.

- Where `cwd` is not a directory in a git repository, or has no task
  directory here or above (§4), `hook` does nothing and exits `0`, so the
  plugin can stay enabled in every repository.
- `SessionStart`: one line on stdout, which Claude Code adds to the
  agent's context. It names the task directory, from the repository root,
  and counts the tasks by status, leaving out statuses no task has:
  ``nimject: 3 tasks in .tasks: 2 open, 1 active. `nimject list` lists
  them.``, or `nimject: no tasks in .tasks.`. Files named like a task that
  do not read as one are counted at the end of the line, followed, unless
  `CLAUDE_CODE_ENABLE_TODO_TOOLS` is on, by the sentence for sessions
  without todo tools (§10.2). The event fires
  again after a compaction, `/clear` and a resume, so the count stays
  current. It also drops what capture and harvest keep in the git
  directory and no longer need (§8.2, §8.4), saying nothing.
- `SessionEnd` and `PreCompact`: `harvest` (§8) of `transcript_path`, run
  from `cwd`, with the lines saying what it filed on stderr instead of
  stdout: a `PreCompact` hook's stdout becomes instructions for the
  compaction summary.
- `PostToolUse`: the todo call it reports is applied to the task directory
  (§8.4).
- Any other event, input that is not such an object, a missing
  `hook_event_name` or `cwd`, a missing `transcript_path` on an event
  that harvests, or a todo call without a `session_id`, or with one or a
  todo id that is not letters, digits, `-` and `_`, is an error.

### 10.2 What capture and harvest can miss

Checked in December 2026 against Claude Code 2.1.336 to 2.1.347
(interactive and `-p`), the TypeScript Agent SDK 0.3.347 and the ACP
adapter claude-agent-acp 0.117.1, with hooks that logged their input and a
copy of the transcript, and against Claude Code's documentation. Each item
says which.

- **Sessions without todo tools** (documented, tested). Claude Code offers
  its task tools by default only on older models; on newer ones only with
  `CLAUDE_CODE_ENABLE_TODO_TOOLS=1`, when a session names them in its
  allowed tools, or in background and cloud sessions. A session without
  them leaves no todos, and the hooks file nothing. A plugin cannot turn
  them on (it has no `env`, and a `SessionStart` hook's `CLAUDE_ENV_FILE`
  reaches only the agent's shell commands); the user sets the variable, in
  their own settings or in a repository's `.claude/settings.json`. Nor can
  the hook tell whether the session has the tools: its input names no
  tools, and the model only sometimes. So unless
  `CLAUDE_CODE_ENABLE_TODO_TOOLS` is on in the hook's environment, the
  `SessionStart` line (§10.1) ends with a sentence asking an agent without
  the tools to file the work it leaves undone with `add` before it ends its
  turn; the skill says the same. That files less than a harvest would: work
  planned in a turn the session ended in the middle of is lost.
- **Killed sessions** (tested). `SessionEnd` fires when a session exits
  normally, on SIGTERM and SIGHUP, when its terminal is closed, and when an
  Agent SDK session is closed or aborted, or its host process is killed.
  It does not fire when Claude Code itself is killed with SIGKILL, and
  presumably not when it crashes. The todos of such a session were filed
  as it ran (§8.4), each as of its last call whose hook finished, so only a
  hook cut off by the kill is lost. Harvest is the backstop for what
  capture missed, such as todo calls made while the plugin was off: it runs
  once the session is resumed and then compacts or ends, because a resumed
  session appends to the same transcript, or by hand on its transcript.
  `SessionStart` does not harvest: on a resume the session is about to
  carry on with those todos, and on a new session nothing tells the
  previous transcript of a session that was killed from one still running
  in another terminal. Claude Code lists running sessions in
  `claude agents --json`, a research preview that takes a process of its
  own, and each transcript directory belongs to the directory a session
  started in, so the next session rarely shares it.
- **ACP sessions** (tested). Clients that speak the Agent Client Protocol,
  such as Delta and Zed, run Claude Code through the claude-agent-acp
  adapter: one adapter process for all of a client's sessions, and one
  Claude Code process per session, which loads user plugins and the
  project's settings, and offers the todo tools without the variable. Its
  `SessionEnd` fires, with reason `other`, when the client closes the
  session (`session/close`) or the adapter's stdin, when the adapter gets
  SIGTERM or SIGKILL, and when the session's own process gets SIGTERM; not
  when that process gets SIGKILL, the case left to harvest.
  `PreCompact` fires on `/compact`; the adapter also compacts an idle
  session above a size of its own, which was not tested.
- **Delta threads** (tested with Delta's CLI, not by hand). Archiving a
  thread ends its session, and its `SessionEnd` hook starts, but Delta
  takes the thread's worktree away about 60 ms later, before the harvest
  can write: a harvest at the end of a Delta thread files nothing. Tasks
  filed while the session ran (§8.4) are in the worktree by then, like any
  other change of the thread. What quitting Delta does to its sessions was
  not tested.
- **Agent SDK sessions** (tested for TypeScript, documented for Python).
  TypeScript SDK sessions fire `SessionStart`, `PreCompact` and
  `SessionEnd` and run the hooks of a plugin loaded through the SDK's
  `plugins` option. The Python SDK cannot register those events as
  callbacks, but runs command hooks from the settings files it loads.
- **The transcript at `SessionEnd`** (tested, not promised). In every
  test the transcript a `SessionEnd` hook read was byte for byte the file
  left once the session was over, the last `TaskUpdate` included. Claude
  Code documents only that the transcript is written asynchronously and
  may lag when any hook fires. A cut-off last line is skipped (§8.1); a
  call never written is not seen.
- **Time** (documented). `SessionEnd` hooks share 1.5 seconds unless
  `CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS` raises it; a timeout a plugin
  sets on its own hook does not. A harvest cut short has filed some todos;
  the next one files the rest.

## 11. Open questions

None at the moment.
