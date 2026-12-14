import std/[algorithm, options, os, sequtils, strutils, unittest]
import results
import task
import taskdir
import commands/add
import support

proc fixedBytes(values: seq[seq[byte]]): RandomBytes =
  var calls = 0
  result = proc(count: int): Result[seq[byte], string] =
    let bytes = values[min(calls, values.high)]
    inc calls
    ok(bytes)

suite "ids":
  test "each random byte picks a character, modulo the alphabet's 32":
    let id = freshId(@[], fixedBytes(@[@[0'u8, 31, 32, 255, 100]])).get
    check id == "0z0z4"
    check isValidId(id)

  test "a taken id is drawn again":
    let bytes = fixedBytes(@[@[0'u8, 0, 0, 0, 0], @[1'u8, 1, 1, 1, 1]])
    check freshId(@["00000"], bytes).get == "11111"

  test "giving up when every draw is taken":
    check freshId(@["00000"], fixedBytes(@[@[0'u8, 0, 0, 0, 0]])).error.startsWith(
      "found no free id"
    )

  test "a file only misnamed still takes its id":
    let repo = freshRepo("taken-ids")
    writeFile(repo / ".tasks" / "k7m2q-ok.md", "")
    writeFile(repo / ".tasks" / "aaaaa.md", "")
    writeFile(repo / ".tasks" / "README.md", "")
    check takenIds(repo / ".tasks").get.sorted == @["aaaaa", "k7m2q"]

suite "drafts":
  test "source is manual unless given":
    let draft = parseDraft("---\ntitle: T\n---\nbody\n").get
    check draft.title == "T"
    check draft.source == srcManual
    check draft.body == "body\n"

  test "every key a draft may hold":
    let draft = parseDraft(
      "---\ntitle: T\nsource: harvest\norigin: o\nrelated: [a]\ndone_when:\n  - d\n---\n"
    ).get
    check draft.source == srcHarvest
    check draft.origin == some("o")
    check draft.related == @["a"]
    check draft.doneWhen == @["d"]

  test "keys nimject fills in are refused":
    check parseDraft("---\ntitle: T\nid: k7m2q\n---\n").error == "unknown key 'id'"
    check parseDraft("---\ntitle: T\nstatus: open\n---\n").error ==
      "unknown key 'status'"
    check parseDraft("---\nsource: manual\n---\n").error == "title: missing"

  test "a draft becomes an open task":
    let draft = Draft(title: "T", source: srcConversation, related: @["a"], body: "b")
    let task = newTask(draft, "k7m2q", "2026-12-14T13:02:11Z")
    check task.status == stOpen
    check task.created == "2026-12-14T13:02:11Z"
    check task.updated == task.created
    check task.related == @["a"]
    check parseTask(renderTask(task)).get == task

suite "finding the task directory":
  test "the nearest one up to the repository root":
    let repo = freshRepo("nearest")
    createDir(repo / "a" / "b")
    check taskDirectoryFrom(repo / "a" / "b", repo) == some(repo / ".tasks")
    createDir(repo / "a" / ".tasks")
    check taskDirectoryFrom(repo / "a" / "b", repo) == some(repo / "a" / ".tasks")

  test "never above the repository root":
    let repo = freshRepo("not-above", withTaskDir = false)
    createDir(repo / "inner")
    discard run("git init -q", repo / "inner")
    check taskDirectoryFrom(repo / "inner", repo / "inner").isNone

suite "nimject add":
  test "a title becomes an open task, and its id is printed":
    let repo = freshRepo("add-title")
    let added = nimject("add 'Retry on 429: sync client'", repo)
    check added.code == 0
    let id = added.output.lastLine
    let files = taskFiles(repo)
    check files == @[repo / ".tasks" / id & "-retry-on-429-sync-client.md"]
    let task = readTask(files[0]).get
    check task.title == "Retry on 429: sync client"
    check task.status == stOpen
    check task.source == srcManual
    check isTimestamp(task.created)
    check task.updated == task.created
    check task.body == ""

  test "a whole task from stdin":
    let repo = freshRepo("add-stdin")
    let input =
      "---\ntitle: From stdin\nsource: conversation\nrelated: [src/a.nim]\n---\n## Why\nBecause.\n"
    let added = nimject("add -", repo, input)
    check added.code == 0
    let task = readTask(taskFiles(repo)[0]).get
    check task.id == added.output.lastLine
    check task.source == srcConversation
    check task.related == @["src/a.nim"]
    check task.body == "## Why\nBecause.\n"

  test "from a subdirectory, into the task directory at the root":
    let repo = freshRepo("add-subdir")
    createDir(repo / "src" / "deep")
    check nimject("add 'From below'", repo / "src" / "deep").code == 0
    check taskFiles(repo).len == 1

  test "every task gets its own id":
    let repo = freshRepo("add-many")
    for i in 1 .. 20:
      check nimject("add 'Task " & $i & "'", repo).code == 0
    let ids = taskFiles(repo).mapIt(it.extractFilename[0 ..< IdLength])
    check ids.len == 20
    check ids.deduplicate.len == 20

  test "refusals write nothing":
    let repo = freshRepo("add-refused")
    check nimject("add '  '", repo).output.lastLine ==
      "nimject: title: must not be empty"
    check nimject("add -", repo, "no frontmatter\n").output.lastLine ==
      "nimject: stdin: does not begin with a `---` line"
    check nimject("add -", repo, "---\ntitle: T\nstatus: done\n---\n").code == 1
    check taskFiles(repo).len == 0

  test "without a task directory":
    let repo = freshRepo("add-no-dir", withTaskDir = false)
    let added = nimject("add 'Lost'", repo)
    check added.code == 1
    check added.output.lastLine.endsWith("; run `nimject init`")
