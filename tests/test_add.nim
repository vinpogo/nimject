import std/[options, os, sequtils, strutils, unittest]
import results
import effects
import commands/[add, show]
import core/[ids, task, taskformat]
import support

proc addIn(dir, title: string, stdin = ""): Result[Effects, string] =
  var effects: Effects
  ?cmdAdd(testContext(dir, stdin), title, effects)
  ok(effects)

suite "nimject add":
  test "a title becomes an open task, and its id is said":
    let repo = freshTaskRepo("add-title")
    let path = repo / ".tasks" / "m7k2q-retry-on-429-sync-client.md"
    let effects = addIn(repo, "  Retry on 429: sync client ").get
    check effects.len == 2
    check effects[0].kind == ekWrite
    check effects[0].path == path
    check effects[1] == say("m7k2q")
    let task = parseTask(effects[0].text).get
    check task ==
      Task(
        id: "m7k2q",
        title: "Retry on 429: sync client",
        status: stOpen,
        created: TestNow,
        updated: TestNow,
        source: srcManual,
      )

  test "a whole task from stdin":
    let repo = freshTaskRepo("add-stdin")
    let input =
      "---\ntitle: From stdin\nsource: conversation\nrelated: [src/a.nim]\n---\n## Why\nBecause.\n"
    let task = parseTask(addIn(repo, StdinTitle, input).get[0].text).get
    check task.title == "From stdin"
    check task.source == srcConversation
    check task.related == @["src/a.nim"]
    check task.body == "## Why\nBecause.\n"

  test "from a subdirectory, into the task directory at the root":
    let repo = freshTaskRepo("add-subdir")
    createDir(repo / "src" / "deep")
    check addIn(repo / "src" / "deep", "From below").get[0].path.parentDir ==
      repo / ".tasks"

  test "an id some file already takes is drawn again":
    let repo = freshTaskRepo("add-taken")
    writeFile(repo / ".tasks" / "m7k2q.md", "misnamed, but taken")
    var effects: Effects
    let context =
      testContext(repo, draws = @[@[20'u8, 7, 19, 2, 23], @[0'u8, 0, 0, 0, 1]])
    check cmdAdd(context, "Second", effects).isOk
    check effects[1] == say("00001")

  test "refusals queue nothing":
    let repo = freshTaskRepo("add-refused")
    check addIn(repo, "  ").error == "title: must not be empty"
    check addIn(repo, StdinTitle, "no frontmatter\n").error ==
      "stdin: does not begin with a `---` line"
    check addIn(repo, StdinTitle, "---\ntitle: T\nstatus: done\n---\n").error ==
      "stdin: unknown key 'status'"
    check addIn(repo, StdinTitle, "---\ntitle: T\nrelated: [src, ../up]\n---\n").error ==
      "stdin: related: '../up' is not a path from the repository root"

  test "without a task directory":
    check addIn(freshRepo("add-no-dir"), "Lost").error ==
      "no task directory here or above; run `nimject init` to create one"

suite "nimject add, never an id a closed task had":
  const
    ClosedDraw = @[19'u8, 7, 20, 2, 23] ## k7m2q, the id of `taskText`.
    NextDraw = @[0'u8, 0, 0, 0, 1] ## 00001
  const NoFiles: seq[(string, string)] = @[]

  proc fileTask(repo, taskDir: string) =
    discard commitAt(
      repo,
      "2026-12-14T12:00:00Z",
      "feat: file k7m2q",
      {taskDir & "/k7m2q-t.md": taskText()},
    )
    removeFile(repo / taskDir / "k7m2q-t.md")

  proc addAgain(dir: string): Result[Effects, string] =
    var effects: Effects
    ?cmdAdd(testContext(dir, draws = @[ClosedDraw, NextDraw]), "Again", effects)
    ok(effects)

  test "a task closed in history keeps its id, and show still finds it":
    let repo = freshTaskRepo("add-closed")
    fileTask(repo, ".tasks")
    discard commitAt(repo, "2026-12-14T13:00:00Z", "fix: close k7m2q", NoFiles)
    let effects = addAgain(repo).get
    check effects[1] == say("00001")
    check perform(effects.written).isOk
    var shown: Effects
    check cmdShow(testContext(repo), "k7m2q", false, shown).isOk
    check shown[0].text.contains("title: T")
    check shown[1].text.endsWith("fix: close k7m2q")

  test "a task closed but not committed yet keeps its id":
    let repo = freshTaskRepo("add-closed-uncommitted")
    fileTask(repo, ".tasks")
    check addAgain(repo).get[1] == say("00001")

  test "in a task directory below the repository root":
    let repo = freshRepo("add-closed-nested")
    createDir(repo / "sub" / ".tasks")
    fileTask(repo, "sub/.tasks")
    check addAgain(repo / "sub").get[1] == say("00001")
    discard commitAt(repo, "2026-12-14T13:00:00Z", "fix: close k7m2q", NoFiles)
    check addAgain(repo / "sub").get[1] == say("00001")

suite "nimject add, end to end":
  test "tasks land in the task directory, each with its own id":
    let repo = freshTaskRepo("add-e2e")
    for i in 1 .. 20:
      check nimject("add 'Task " & $i & "'", repo).code == 0
    let ids = taskFiles(repo).mapIt(it.extractFilename[0 ..< IdLength])
    check ids.len == 20
    check ids.deduplicate.len == 20

  test "stdin, and the id printed is the file's":
    let repo = freshTaskRepo("add-e2e-stdin")
    let added = nimject("add -", repo, "---\ntitle: Piped\n---\nbody\n")
    check added.code == 0
    check taskFiles(repo) == @[repo / ".tasks" / added.output.lastLine & "-piped.md"]

  test "a title that starts with a dash, after --":
    let repo = freshTaskRepo("add-e2e-dash")
    let added = nimject("add -- '-v flag ignored'", repo)
    check added.code == 0
    check nimject("show --json " & added.output.lastLine, repo).output.contains(
      "\"title\":\"-v flag ignored\""
    )

  test "a refusal writes nothing and exits 1":
    let repo = freshTaskRepo("add-e2e-refused")
    check nimject("add '  '", repo) == ("nimject: title: must not be empty", 1)
    check taskFiles(repo).len == 0
