import std/[os, osproc, strutils, unittest]
import support

proc runSplit(arguments, dir: string): tuple[stdout, stderr: string, code: int] =
  ## `nimject <arguments>` in `dir`, its stdout and stderr apart.
  let errors = dir / "stderr.txt"
  let (output, code) = execCmdEx(
    quoteShell(ProjectRoot / "nimject") & " " & arguments & " 2>" & quoteShell(errors),
    workingDir = dir,
  )
  result = (output.strip, readFile(errors).strip, code)
  removeFile(errors)

suite "--dry-run, end to end":
  test "add: the id on stdout as in a real run, the file only described":
    let repo = freshTaskRepo("dry-add")
    let run = runSplit("add 'Fix the thing' --dry-run", repo)
    check run.code == 0
    check run.stdout.len == 5
    check run.stderr.startsWith(
      "would write .tasks/" & run.stdout & "-fix-the-thing.md ("
    )
    check run.stderr.endsWith(" bytes)\ndry run: nothing was written or deleted")
    check taskFiles(repo).len == 0

  test "init, with the flag before the command, from a subdirectory":
    let repo = freshRepo("dry-init")
    createDir(repo / "sub")
    let run = runSplit("--dry-run init", repo / "sub")
    check run.code == 0
    check run.stderr ==
      "would create directory .tasks\nwould write .tasks/.gitkeep (0 bytes)\n" &
      "dry run: nothing was written or deleted"
    check not dirExists(repo / ".tasks")

  test "a refusal is still a refusal":
    let repo = freshTaskRepo("dry-refused")
    let run = runSplit("add '  ' --dry-run", repo)
    check run.code == 1
    check "title: must not be empty" in run.stderr
