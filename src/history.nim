## Closed tasks (design-doc §6): their files are gone from the task directory,
## and git history is their record. Reads; never writes.

import std/[algorithm, options, sequtils, strutils, sugar, times]
import results
import ./gitutils
import ./store
import ./sysio
import ./core/[ids, task]

type ClosedTask* = object
  file*: TaskFile ## The task as its file was before it was deleted, and where.
  raw*: string ## That file, byte for byte.
  closing*: Commit ## The commit that deleted it.

proc closingTime*(closed: ClosedTask): string =
  timestampOf(fromUnix(closed.closing.time))

proc deletions(
    repoRoot, taskDir, prefix: string
): Result[seq[tuple[id, path: string, closing: Commit]], string] =
  ## Every deletion of a file named like a task whose id starts with `prefix`,
  ## newest first. The path is relative to the repository root.
  if not prefix.allIt(it in IdAlphabet) or not ?hasCommits(repoRoot):
    return ok(newSeq[tuple[id, path: string, closing: Commit]]())
  let pattern = ":(top,glob)" & relativePath(taskDir, repoRoot) & "/" & prefix & "*.md"
  var found: seq[tuple[id, path: string, closing: Commit]]
  for commit in ?commitsDeleting(repoRoot, @[pattern]):
    for change in commit.files:
      let maybeId = idOfFileName(extractFilename(change.path))
      if maybeId.isSome:
        found.add((maybeId.get, change.path, commit))
  ok(found)

proc resolveClosed*(
    repoRoot, taskDir, reference: string
): Result[Option[ClosedTask], string] =
  ## The one closed task whose id is `reference` or starts with it, as its
  ## latest deletion left it; none when no closed task's id starts so.
  let found = ?deletions(repoRoot, taskDir, reference)
  let ids = found.mapIt(it.id).deduplicate.sorted
  if ids.len == 0:
    return ok(none(ClosedTask))
  if ids.len > 1:
    return err("'" & reference & "' is ambiguous among closed tasks: " & ids.join(", "))
  let (_, path, closing) = found[0]
  let raw = ?fileBefore(repoRoot, closing.hash, path)
  let task = ?taskIn(extractFilename(path), raw).mapErr(
    e => path & " before " & closing.shortHash & ": " & e
  )
  ok(
    some(
      ClosedTask(
        file: TaskFile(path: repoRoot / path, task: task), raw: raw, closing: closing
      )
    )
  )

proc idsInUse*(repoRoot, taskDir: string): Result[seq[string], string] =
  ## The ids a new task must not take (§5.1): those a file of the task
  ## directory starts with, on disk or at HEAD, which covers a task closed but
  ## not committed yet, and those of the tasks closed in its history, which
  ## `show` still finds.
  var ids = ?takenIds(taskDir)
  if ?hasCommits(repoRoot):
    for path in ?filesAtHead(repoRoot, relativePath(taskDir, repoRoot)):
      let maybeId = idTakenBy(extractFilename(path))
      if maybeId.isSome:
        ids.add(maybeId.get)
  ok(ids & (?deletions(repoRoot, taskDir, "")).mapIt(it.id))

proc everCommitted*(repoRoot, taskDir, text: string): Result[bool, string] =
  ## Whether `text` was ever part of a task file in a commit HEAD contains:
  ## how a task closed since is still found by what it said, such as its
  ## origin.
  everMentioned(repoRoot, text, @[":(top)" & relativePath(taskDir, repoRoot)])
