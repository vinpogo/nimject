## Shared fixtures for the end-to-end tests: throwaway git repositories in the
## system temp directory, driven through the freshly built binary at the
## project root (`just build`), as a user would.

import std/[os, osproc, strutils]

const ProjectRoot* = currentSourcePath().parentDir().parentDir()

let
  binaryPath* = ProjectRoot / "nimject"
  testRoot* =
    if existsEnv("NIMJECT_TEST_DIR"):
      getEnv("NIMJECT_TEST_DIR")
    else:
      getTempDir() / "nimject-tests"

proc run*(command: string, dir: string, input = ""): tuple[output: string, code: int] =
  let r = execCmdEx(command, workingDir = dir, input = input)
  (r.output, r.exitCode)

proc nimject*(
    arguments: string, dir: string, input = ""
): tuple[output: string, code: int] =
  doAssert fileExists(binaryPath), "build nimject first: " & binaryPath & " is missing"
  run(quoteShell(binaryPath) & " " & arguments, dir, input)

proc freshRepo*(name: string, withTaskDir = true): string =
  ## An empty git repository, with an empty task directory unless told not to.
  ## Resolved, as git reports it, since the temp directory may be a link.
  result = testRoot / name
  removeDir(result)
  createDir(result)
  result = expandFilename(result)
  let initialized = run("git init -q", result)
  doAssert initialized.code == 0, "git init failed: " & initialized.output
  if withTaskDir:
    createDir(result / ".tasks")

proc taskFiles*(repo: string): seq[string] =
  for kind, path in walkDir(repo / ".tasks"):
    if kind == pcFile:
      result.add(path)

proc lastLine*(output: string): string =
  output.strip.splitLines[^1]
