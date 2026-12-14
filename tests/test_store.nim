import std/[options, os, sequtils, strutils, unittest]
import results
import effects
import store
import core/[task, taskformat]
import support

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
    check findTaskDir(freshDir("find-outside")).error.startsWith(
      "not inside a git repository"
    )

suite "reading task files":
  test "errors name the file":
    let dir = freshDir("read-errors")
    let path = dir / "k7m2q-t.md"
    writeFile(path, taskText().replace("status: open", "status: done"))
    check readTaskFile(path).error.startsWith(path & ": status:")

  test "the id must match the file name":
    let path = freshDir("read-mismatch") / "aaaaa-t.md"
    writeFile(path, taskText())
    check readTaskFile(path).error == path & ": id: 'k7m2q' does not match the file name"

  test "a file not named like a task":
    check readTaskFile("/x/notes.md").error ==
      "/x/notes.md: not named like a task, <id>-<slug>.md"

  test "every task of the repository's own task directory reads":
    # The nix build sees the sources only, without the task directory.
    if dirExists(ProjectRoot / ".tasks"):
      let found = entries(ProjectRoot / ".tasks").get
      check found.len > 0
      check found.problems == newSeq[string]()

suite "the files of a task directory":
  proc populated(name: string): string =
    result = freshTaskRepo(name) / ".tasks"
    writeFile(result / "k7m2q-good.md", taskText())
    writeFile(result / "k7abc-broken.md", "no frontmatter\n")
    writeFile(result / "aaaaa.md", "misnamed")
    writeFile(result / "README.md", "")
    writeFile(result / ".gitkeep", "")

  test "every file takes the id it starts with":
    let taken = takenIds(populated("taken")).get
    check taken.len == 3
    check "aaaaa" in taken and "k7m2q" in taken and "k7abc" in taken

  test "entries: files named like a task, read or not, by name":
    let dir = populated("entries")
    let found = entries(dir).get
    check found.mapIt(it.id) == @["k7abc", "k7m2q"]
    check found.taskFiles.mapIt(it.task.id) == @["k7m2q"]
    check found.problems ==
      @[dir / "k7abc-broken.md" & ": does not begin with a `---` line"]

  test "an empty task directory has no entries":
    check entries(freshTaskRepo("entries-empty") / ".tasks").get.len == 0

suite "resolving an id":
  let dir = freshTaskRepo("resolve") / ".tasks"
  writeFile(dir / "k7m2q-good.md", taskText())
  writeFile(dir / "k7abc-broken.md", "no frontmatter\n")
  writeFile(dir / "m8888-other.md", taskText().replace("k7m2q", "m8888"))
  let found = entries(dir).get

  test "by the whole id or a unique prefix":
    check found.resolve("k7m2q").get.path == dir / "k7m2q-good.md"
    check found.resolve("k7m").get.task.id == "k7m2q"
    check found.resolve("m8").get.task.id == "m8888"

  test "a prefix too short, unknown or ambiguous":
    check found.resolve("k").error == "'k': give an id, or at least 2 characters of one"
    check found.resolve("zz").error == "no task with an id starting 'zz'"
    check found.resolve("k7").error ==
      "'k7' is ambiguous: k7abc-broken.md, k7m2q-good.md"

  test "a task that does not read says why":
    check found.resolve("k7a").error ==
      dir / "k7abc-broken.md" & ": does not begin with a `---` line"

suite "changing task files":
  test "a new task is named for its id and title":
    let task = parseTask(taskText().replace("title: T", "title: Fix it")).get
    check newTaskFile("/r/.tasks", task).path == "/r/.tasks/k7m2q-fix-it.md"

  test "a task saved again keeps its file, whatever its title now":
    var file =
      TaskFile(path: "/r/.tasks/k7m2q-old-name.md", task: parseTask(taskText()).get)
    file.task.title = "A new title"
    check file.save == writeTo(file.path, renderTask(file.task))
    check file.remove == deleteAt("/r/.tasks/k7m2q-old-name.md")
