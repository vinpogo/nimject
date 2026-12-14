import std/[os, unittest]
import results
import effects
import commands/init
import support

proc initIn(dir: string): Result[Effects, string] =
  var effects: Effects
  ?cmdInit(testContext(dir), effects)
  ok(effects)

suite "nimject init":
  test "creates the task directory at the root, from anywhere in the repository":
    let repo = freshRepo("init-create")
    createDir(repo / "sub")
    check initIn(repo / "sub").get ==
      @[
        createDirectory(repo / ".tasks"),
        writeTo(repo / ".tasks" / ".gitkeep", ""),
        say("Created the task directory at " & repo / ".tasks"),
      ]

  test "running it again changes nothing":
    let repo = freshTaskRepo("init-again")
    check initIn(repo).get ==
      @[say("The task directory is already at " & repo / ".tasks")]

  test "refuses a file in the way":
    let repo = freshRepo("init-file")
    writeFile(repo / ".tasks", "")
    check initIn(repo).error == repo / ".tasks" & " exists and is not a directory"

  test "refuses outside a git repository":
    let dir = freshDir("init-outside")
    check initIn(dir).error == "not inside a git repository: " & dir

suite "nimject init, end to end":
  test "the directory is there afterwards, and a second run keeps what it holds":
    let repo = freshRepo("init-e2e")
    check nimject("init", repo) ==
      ("Created the task directory at " & repo / ".tasks", 0)
    check readFile(repo / ".tasks" / ".gitkeep") == ""
    writeFile(repo / ".tasks" / "aaaaa-t.md", "kept")
    check nimject("init", repo).code == 0
    check readFile(repo / ".tasks" / "aaaaa-t.md") == "kept"

  test "a refusal exits 1 with the reason":
    let dir = freshDir("init-e2e-outside")
    check nimject("init", dir) == ("nimject: not inside a git repository: " & dir, 1)
