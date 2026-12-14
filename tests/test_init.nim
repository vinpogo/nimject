import std/[options, os, strutils, unittest]
import results
import support
import taskdir

suite "finding the task directory":
  test "the nearest one between the working directory and the repository root":
    let repo = freshRepo("find-nearest")
    createDir(repo / "a" / "b" / "c")
    createDir(repo / ".tasks")
    check findTaskDir(repo / "a" / "b" / "c").get == repo / ".tasks"
    createDir(repo / "a" / ".tasks")
    check findTaskDir(repo / "a" / "b" / "c").get == repo / "a" / ".tasks"
    check findTaskDir(repo).get == repo / ".tasks"

  test "none above the repository root":
    let outer = freshDir("find-outer")
    createDir(outer / ".tasks")
    let repo = outer / "repo"
    createDir(repo)
    check execShellCmd("git init -q " & quoteShell(repo)) == 0
    check nearestTaskDir(repo, repo).isNone
    check findTaskDir(repo).error ==
      "no task directory here or above; run `nimject init` to create one"

  test "a file named .tasks is not the task directory":
    let repo = freshRepo("find-file")
    writeFile(repo / ".tasks", "")
    check findTaskDir(repo).isErr

  test "outside a git repository":
    let dir = freshDir("find-outside")
    check findTaskDir(dir).error.startsWith("not inside a git repository")

suite "nimject init":
  test "creates the task directory at the root, from anywhere in the repository":
    let repo = freshRepo("init-create")
    createDir(repo / "sub")
    check nimject("init", repo / "sub") ==
      ("Created the task directory at " & repo / ".tasks", 0)
    check dirExists(repo / ".tasks")
    check readFile(repo / ".tasks" / ".gitkeep") == ""
    check findTaskDir(repo / "sub").get == repo / ".tasks"

  test "running it again is not an error":
    let repo = freshRepo("init-again")
    check nimject("init", repo).code == 0
    writeFile(repo / ".tasks" / "aaaaa-t.md", "kept")
    check nimject("init", repo) ==
      ("The task directory is already at " & repo / ".tasks", 0)
    check readFile(repo / ".tasks" / "aaaaa-t.md") == "kept"

  test "refuses a file in the way":
    let repo = freshRepo("init-file")
    writeFile(repo / ".tasks", "")
    check nimject("init", repo) ==
      ("nimject: " & repo / ".tasks" & " exists and is not a directory", 1)

  test "refuses outside a git repository":
    let dir = freshDir("init-outside")
    check nimject("init", dir) == ("nimject: not inside a git repository: " & dir, 1)
    check not dirExists(dir / ".tasks")
