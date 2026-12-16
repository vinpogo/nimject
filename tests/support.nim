## Shared fixtures. Repos live in the system temp directory rather than inside
## the checkout, so a test never finds the checkout's own repository or task
## directory. Each suite takes a directory of its own there, so runs from
## several worktrees at once do not meet, and removes it when it exits. Set
## `NIMJECT_TEST_DIR` to put them elsewhere and keep them.
##
## Command tests call the command with a `testContext` and check the effects it
## queues; only a few end-to-end tests run the `nimject` binary at the project
## root, which `just test` builds first.

import std/[exitprocs, os, osproc, streams, strutils, tempfiles]
import results
import context
import effects
import core/ids

const
  ProjectRoot* = currentSourcePath().parentDir().parentDir()
  TestNow* = "2026-12-14T13:02:11Z"

proc ownTestRoot(): string =
  result = createTempDir("nimject-tests-", "")
  let root = result
  addExitProc(
    proc() =
      removeDir(root)
  )

let testRoot* =
  if existsEnv("NIMJECT_TEST_DIR"):
    getEnv("NIMJECT_TEST_DIR")
  else:
    ownTestRoot()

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

proc commitAt*(
    repo, date, subject: string, files: openArray[(string, string)]
): string =
  ## Writes `files` (path relative to `repo`, contents), stages everything and
  ## commits it as authored and committed at `date`. Returns the full hash.
  for (path, contents) in files:
    createDir(parentDir(repo / path))
    writeFile(repo / path, contents)
  let dated = "GIT_AUTHOR_DATE=" & date & " GIT_COMMITTER_DATE=" & date & " "
  for command in [
    "git add -A",
    dated & "git -c user.name=t -c user.email=t@t commit -q --allow-empty -m " &
      quoteShell(subject),
  ]:
    let (output, code) = execCmdEx(command, workingDir = repo)
    doAssert code == 0, command & " failed: " & output
  let (hash, code) = execCmdEx("git rev-parse HEAD", workingDir = repo)
  doAssert code == 0, hash
  hash.strip

proc fixedBytes*(draws: seq[seq[byte]]): RandomBytes =
  ## Each call answers the next draw, the last one again once they run out.
  var calls = 0
  result = proc(count: int): Result[seq[byte], string] =
    let bytes = draws[min(calls, draws.high)]
    inc calls
    ok(bytes)

proc testContext*(
    workingDir: string,
    stdin = "",
    draws = @[@[20'u8, 7, 19, 2, 23]],
    env: seq[(string, string)] = @[],
): Context =
  ## At `TestNow`, with `stdin`, random bytes that draw the id `m7k2q`, and
  ## only the variables of `env` set.
  Context(
    workingDir: workingDir,
    now: TestNow,
    randomBytes: fixedBytes(draws),
    readStdin: proc(): Result[string, string] =
      ok(stdin),
    environment: proc(name: string): string =
      for (key, value) in env:
        if key == name:
          return value
      "",
  )

proc taskText*(extra = "", body = ""): string =
  ## A valid task file, id `k7m2q`, with `extra` frontmatter lines.
  "---\nid: k7m2q\ntitle: T\nstatus: open\ncreated: 2026-12-14T13:02:11Z\n" &
    "updated: 2026-12-14T13:02:11Z\nsource: manual\n" & extra & "---\n" & body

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

proc nimjectStdout*(arguments: seq[string], dir: string): string =
  ## `nimject <arguments>` run in `dir`: its stdout exactly as written, stderr
  ## left out.
  let process = startProcess(ProjectRoot / "nimject", dir, arguments, options = {})
  result = process.outputStream.readAll()
  discard process.waitForExit()
  process.close()

proc taskFiles*(repo: string): seq[string] =
  ## The files of the repository's task directory, dotfiles left out.
  for kind, path in walkDir(repo / ".tasks"):
    if kind == pcFile and not path.extractFilename.startsWith("."):
      result.add(path)

proc lastLine*(output: string): string =
  output.strip.splitLines[^1]

func written*(effects: Effects): seq[Effect] =
  ## The effects that change files.
  for effect in effects:
    if effect.changesFiles:
      result.add(effect)

func tasksWritten*(effects: Effects): seq[Effect] =
  ## The effects that write a file in a `.tasks` directory.
  for effect in effects:
    if effect.kind == ekWrite and effect.path.parentDir.extractFilename == ".tasks":
      result.add(effect)
