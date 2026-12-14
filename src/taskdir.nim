## Where the task directory is (design-doc §4).

import std/options
import results
import ./sysio
import ./gitutils

const
  TaskDirName* = ".tasks"
  KeepFileName* = ".gitkeep" ## Keeps an empty task directory in git.

proc nearestTaskDir*(start, repoRoot: string): Option[string] =
  ## The nearest task directory from `start` up to `repoRoot`, both included.
  ## Both are real paths.
  var dir = start
  while true:
    if directoryAt(dir / TaskDirName):
      return some(dir / TaskDirName)
    if dir == repoRoot or parentDir(dir) == dir:
      return none(string)
    dir = parentDir(dir)

proc findTaskDir*(start: string): Result[string, string] =
  ## The task directory the commands run from `start` work on.
  let here = ?realPath(start)
  let maybeTaskDir = nearestTaskDir(here, ?findRepoRoot(here))
  if maybeTaskDir.isNone:
    return err("no task directory here or above; run `nimject init` to create one")
  ok(maybeTaskDir.get)
