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

proc freshTaskRepo*(name: string): string =
  ## An empty git repository with an empty task directory.
  result = freshRepo(name)
  createDir(result / ".tasks")

proc nimject*(
    arguments: string, dir: string, input = ""
): tuple[output: string, code: int] =
  ## `nimject <arguments>` run in `dir` with `input` on stdin, its stdout and
  ## stderr together.
  let (output, code) = execCmdEx(
    quoteShell(ProjectRoot / "nimject") & " " & arguments,
    workingDir = dir,
    input = input,
  )
  (output.strip(leading = false), code)

proc taskFiles*(repo: string): seq[string] =
  ## The files of the repository's task directory, `.gitkeep` left out.
  for kind, path in walkDir(repo / ".tasks"):
    if kind == pcFile and not path.extractFilename.startsWith("."):
      result.add(path)

proc lastLine*(output: string): string =
  output.strip.splitLines[^1]
