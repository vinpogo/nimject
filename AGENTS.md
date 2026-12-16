# Working in this repository

## Commits

- Conventional Commits; nimver reads the version bump off them.
- A commit message is the subject line only. No body.
- The only footer allowed is `Release-Note:`, when the changelog should say
  something other than the subject. No `Co-Authored-By` or any other footer.
- Breaking changes are marked with `!` in the subject, since the
  `BREAKING CHANGE:` footer is not allowed.
- nimver's commit-msg hook checks the subject; the rest is on you. Run
  `nimver install-hooks` once in a fresh clone; worktrees share the hook.

## nimject tracks itself

- The work on nimject lives in `.tasks/`. Read it before starting, and pick
  a task rather than inventing work.
- Until the commands exist, edit task files by hand, following
  design-doc.md §5. Once a command exists, use it: `just build`, then
  `./nimject <command>`.
- File new tasks with `./nimject add`, as a whole task on stdin
  (`./nimject add -`) when it has related paths, done_when or a body.
- Set a task you work on to `status: active`.
- Close a task by deleting its file **in the commit that finishes the
  work**. That commit is the task's record.
- Work that comes up and is not done now becomes a new task, not a TODO
  comment.

## Design

- [design-doc.md](./design-doc.md) is the contract: file formats, commands,
  invariants. No module names, algorithms or tuned values in it.
- Change it only when the contract changes, in the same commit as the code.

## Architecture

Layers, from the inside out. A module imports only from its own layer or
the ones above it in this list.

- `src/core/`: the domain, pure. The task model (`task.nim`), how a task's
  status moves (`lifecycle.nim`: `started`, `suspected`, `reopened`), ids
  and file names (`ids.nim`), the text format (`taskformat.nim`), tasks as
  JSON (`taskjson.nim`, the one shape every `--json` uses), the todo list a
  Claude Code transcript leaves (`transcript.nim`). No I/O, no effects, no
  git.
- `src/sysio.nim`, `src/gitutils.nim`: the only modules that touch the
  operating system or run git. Everything returns `Result`.
- `src/effects.nim`: the changes a command asks for, as data. `perform` is
  the only place files are written or deleted; `describe` says what an
  effect would do.
- `src/store.nim`: the task directory. Finding it, reading its files
  (`entries`, `resolve` by id or prefix, `taskFiles`, `problems`), and the
  effects that change it (`save`, `remove`, `newTaskFile`). A task saved
  again keeps the file it was read from.
- `src/history.nim`: closed tasks, from git history (`resolveClosed`: the
  latest deletion of a task file whose id starts with a prefix, and the file
  as it was before it; `idsInUse`: the ids a new task must not take, those
  of closed tasks included).
- `src/context.nim`: what a command takes from the world: working
  directory, the time of the run, randomness, stdin. Commands never call
  `getTime`, read stdin or draw random bytes themselves.
- `src/commands/<name>.nim`: one command per module, exporting
  `cmd<Name>(ctx, …, effects)` and the `<Name>Command` the CLI lists. A new
  command is a new module and one entry in `src/nimject.nim`. The one
  exception, `capture.nim`, is the `PostToolUse` part of `hook`.
- `src/cli.nim`: the command-line parser, shared with nimver. Keep nimject
  specifics out of it.

Outside `src/`, `plugin/` is the Claude Code plugin (design-doc §10) and
`.claude-plugin/marketplace.json` the marketplace that lists it. Its hooks
run `nimject hook`; `tests/test_plugin.nim` checks the plugin against the
binary, and `claude plugin validate plugin` checks it against Claude Code.

## Every command is a pipeline

- A command reads what it needs and returns a nim-results
  `Result[T, string]`. It never prints, writes a file or deletes one itself:
  it queues `Effect`s, and `run` in `src/nimject.nim` performs them once the
  command is done.
- `--dry-run` is a flag of the whole program (`initCli(flags = …)`), not of
  each command: `run` replaces every effect that changes files with a line
  saying what it would do (`effects.dryRun`). A new command gets it for
  free; it must not declare `--dry-run` itself, and it must never write
  except through effects, or a dry run would not be dry.
- Queue a change only after the command's last step that can fail.
- `--json` output is one JSON document queued with `say`; anything else for
  people goes to stderr with `warn`.
- nimject's own code does not raise. Return `err(...)`, chain with `?`, and
  wrap a standard library call that raises in
  `catch(...).mapErr(e => e.msg)`. Defects are the exception.
- Test a command by calling `cmd<Name>` with `testContext` (tests/support.nim)
  and comparing the effects it queued. Keep end-to-end tests that run the
  binary to a few per command.

## Everyday conventions

- Work in the dev shell: `direnv allow` once (`.envrc` uses the flake), or
  `nix develop`. It brings nim, nimble, nph, nimver and just.
- `just` lists the repository's scripts. `just ci` is what a commit should
  pass.
- After cloning, run `just setup`: with `nimble.lock` present, a plain
  `nim c` finds dependencies only through the `nimble.paths` it writes.
- A dependency pinned in `nimble.lock` is pinned again as a flake input;
  `just nix-check` fails when the two disagree.
- A variable or parameter that holds an `Option` is named `maybe<Thing>`.
- Prefer readable code over comments.
- Format before committing: `just fmt` (nph for Nim, nixfmt for the flake).
- Suites are `tests/test_*.nim`; shared fixtures live in
  `tests/support.nim`; throwaway repos go under a directory of their own in
  the system temp directory, one per suite run, or `NIMJECT_TEST_DIR`.
  `just test` runs them all, `just test tests/test_<name>.nim` one. Do not
  rely on `nimble test`: it exits 0 even when a suite fails.

## Releasing

- `just bump` cuts a release: nimver sets the version in the three
  manifests (`nimject.nimble`, `package.json`,
  `plugin/.claude-plugin/plugin.json`), writes `CHANGELOG.md`, commits and
  tags `v<version>`. Push with `git push --follow-tags`. An installed plugin
  updates only when its version changes, so it follows the releases.
- The tag runs `.github/workflows/release.yml`: static binaries for Linux
  (musl), macOS and Windows, the npm package `@vingy/nimject`, and a GitHub
  release whose notes are nimver's changelog entry.
- `just smoke-npm` packs the npm package around a local build and smoke
  tests it, as the release does on every platform.
- `just ci` lints the workflows (actionlint, shellcheck). Pin every action
  by commit hash.
