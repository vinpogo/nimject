## Where the task directory is (design-doc §4).

import std/[options, os]
import results
import ./sysio
import ./gitutils

const TaskDirName* = ".tasks"

proc taskDirectoryFrom*(start, repoRoot: string): Option[string] =
  ## The nearest task directory from `start` up to `repoRoot`, both included.
  ## Only `repoRoot` is looked at when `start` is not inside it.
  var dir = if start == repoRoot or start.isRelativeTo(repoRoot): start else: repoRoot
  while true:
    if directoryAt(dir / TaskDirName):
      return some(dir / TaskDirName)
    if dir == repoRoot or dir.parentDir == dir:
      return none(string)
    dir = dir.parentDir

proc findTaskDirectory*(): Result[string, string] =
  let repoRoot = ?findRepoRoot()
  let maybeTaskDir = taskDirectoryFrom(?currentDirectory(), repoRoot)
  if maybeTaskDir.isNone:
    return err(
      "no " & TaskDirName & "/ directory between here and the repository root " &
        repoRoot & "; run `nimject init`"
    )
  ok(maybeTaskDir.get)
