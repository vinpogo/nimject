## Shared fixtures. Repos live in the system temp directory rather than inside
## the checkout, so a test never finds the checkout's own repository or task
## directory. Set `NIMJECT_TEST_DIR` to put them elsewhere.
##
## The end-to-end tests run the `nimject` binary at the project root:
## `just test` builds it first.

import std/[os, osproc, strutils]

const ProjectRoot* = currentSourcePath().parentDir().parentDir()

let testRoot* =
  if existsEnv("NIMJECT_TEST_DIR"):
    getEnv("NIMJECT_TEST_DIR")
  else:
    getTempDir() / "nimject-tests"

proc freshDir*(name: string): string =
  ## An empty directory, not inside any git repository.
  result = testRoot / name
  removeDir(result)
  createDir(result)

proc freshRepo*(name: string): string =
  ## An empty git repository.
  result = freshDir(name)
  let (output, code) = execCmdEx("git init -q", workingDir = result)
  doAssert code == 0, "git init failed: " & output

proc nimject*(arguments: string, dir: string): tuple[output: string, code: int] =
  ## `nimject <arguments>` run in `dir`, its stdout and stderr together.
  let (output, code) =
    execCmdEx(quoteShell(ProjectRoot / "nimject") & " " & arguments, workingDir = dir)
  (output.strip(leading = false), code)
