# Working in this repository

## Commits

- Conventional Commits; nimver reads the version bump off them.
- A commit message is the subject line only. No body.
- The only footer allowed is `Release-Note:`, when the changelog should say
  something other than the subject. No `Co-Authored-By` or any other footer.
- Breaking changes are marked with `!` in the subject, since the
  `BREAKING CHANGE:` footer is not allowed.
- `scripts/hooks/commit-msg` enforces all of this. `.agents/prepare` points
  `core.hooksPath` at `scripts/hooks`; run it once in a fresh clone.

## nimject tracks itself

- The work on nimject lives in `.tasks/`. Read it before starting, and pick
  a task rather than inventing work.
- Until the commands exist, edit task files by hand, following
  design-doc.md §5. Once a command exists, use it.
- Set a task you work on to `status: active`.
- Close a task by deleting its file **in the commit that finishes the
  work**. That commit is the task's record.
- Work that comes up and is not done now becomes a new task, not a TODO
  comment.

## Design

- [design-doc.md](./design-doc.md) is the contract: file formats, commands,
  invariants. No module names, algorithms or tuned values in it.
- Change it only when the contract changes, in the same commit as the code.

## Every command is a pipeline

- A command reads what it needs and returns a nim-results
  `Result[T, string]`. It never prints, writes a file or deletes one itself:
  it queues `Effect`s (`src/effects.nim`), and `run` in `src/nimject.nim`
  performs them once the command is done. `--dry-run` prints the queue
  instead.
- Queue a change only after the command's last step that can fail.
- nimject's own code does not raise. Return `err(...)`, chain with `?`, and
  wrap a standard library call that raises in
  `catch(...).mapErr(e => e.msg)`. Defects are the exception.

## Everyday conventions

- After cloning, run `nimble setup`: with `nimble.lock` present, a plain
  `nim c` finds dependencies only through the `nimble.paths` it writes.
- A variable or parameter that holds an `Option` is named `maybe<Thing>`.
- Prefer readable code over comments.
- Format Nim with nph before committing: `nph src tests`.
- Suites are `tests/test_*.nim`; shared fixtures live in
  `tests/support.nim`; throwaway repos go under the system temp directory.
  Run one with `nim c -r --hints:off --path:src tests/test_<name>.nim`.
