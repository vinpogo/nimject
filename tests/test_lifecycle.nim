import std/[options, os, osproc, strutils, unittest]
import results
import effects
import store
import commands/lifecycle
import core/[lifecycle, task, taskformat]
import support

const Before = "2026-12-01T00:00:00Z"

proc taskIn(repo: string, status = "open", extra = ""): string =
  ## Writes task k7m2q, last updated `Before`, into the repository's task
  ## directory; answers its path.
  result = repo / ".tasks" / "k7m2q-old-slug.md"
  writeFile(
    result,
    taskText(extra = extra, body = "## Why\nKept.\n")
      .replace("status: open", "status: " & status)
      .replace("updated: " & TestNow, "updated: " & Before),
  )

proc commitIn(repo: string): string =
  ## An empty commit in `repo`; answers its full hash.
  let (output, code) = execCmdEx(
    "git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m c" &
      " && git rev-parse HEAD",
    workingDir = repo,
  )
  doAssert code == 0, output
  output.strip

proc savedIn(effects: Effects): Task =
  doAssert effects[0].kind == ekWrite
  parseTask(effects[0].text).get

const SomeEvidence = Evidence(commit: "abc1234", reason: "looks done")

suite "moves":
  let open = Task(id: "k7m2q", title: "T", status: stOpen, updated: Before)

  test "start: from open or suspected, setting evidence aside":
    check open.started(TestNow).get.status == stActive
    check open.started(TestNow).get.updated == TestNow
    let wasSuspected = open.suspected(SomeEvidence, Before).started(TestNow).get
    check wasSuspected.status == stActive
    check wasSuspected.evidence.len == 0
    check open.started(Before).get.started(TestNow).error == "k7m2q is already active"

  test "suspect: from any status, evidence added to what there is":
    let once = open.suspected(SomeEvidence, TestNow)
    check once.status == stSuspected
    check once.evidence == @[SomeEvidence]
    check once.updated == TestNow
    let other = Evidence(commit: "def5678", reason: "also this")
    check once.suspected(other, TestNow).evidence == @[SomeEvidence, other]
    check open.started(Before).get.suspected(SomeEvidence, TestNow).status == stSuspected

  test "reopen: from active or suspected, without evidence":
    let reopened = open.suspected(SomeEvidence, Before).reopened(TestNow).get
    check reopened.status == stOpen
    check reopened.evidence.len == 0
    check reopened.updated == TestNow
    check open.started(Before).get.reopened(TestNow).get.status == stOpen
    check open.reopened(TestNow).error == "k7m2q is already open"

suite "start, suspect, reopen":
  test "start saves the task where it was, canonical, and says how it moved":
    let repo = freshTaskRepo("life-start")
    let path = taskIn(repo)
    var effects: Effects
    check cmdStart(testContext(repo), "k7m", effects).isOk
    check effects[0].path == path
    check effects[1] == say("k7m2q: open → active")
    let saved = savedIn(effects)
    check saved.status == stActive
    check saved.updated == TestNow
    check saved.body == "## Why\nKept.\n"
    check effects[0].text == renderTask(saved)

  test "a refused move queues nothing":
    let repo = freshTaskRepo("life-refused")
    discard taskIn(repo, "active")
    var effects: Effects
    check cmdStart(testContext(repo), "k7m2q", effects).error ==
      "k7m2q is already active"
    check cmdReopen(testContext(repo), "k7m2q", effects).isOk
    effects.setLen(0)
    discard taskIn(repo, "open")
    check cmdReopen(testContext(repo), "k7m2q", effects).error == "k7m2q is already open"
    check effects.len == 0

  test "suspect records the commit's full hash and the reason":
    let repo = freshTaskRepo("life-suspect")
    discard taskIn(repo, "active")
    let hash = commitIn(repo)
    var effects: Effects
    check cmdSuspect(
      testContext(repo), "k7", some(hash[0 .. 6]), some("  retry added  "), effects
    ).isOk
    check effects[1] == say("k7m2q: active → suspected")
    check savedIn(effects).evidence == @[Evidence(commit: hash, reason: "retry added")]

  test "suspect refuses what it cannot record":
    let repo = freshTaskRepo("life-suspect-refused")
    discard taskIn(repo)
    let hash = commitIn(repo)
    var effects: Effects
    let ctx = testContext(repo)
    check cmdSuspect(ctx, "k7", none(string), some("r"), effects).error ==
      "`suspect` needs --commit <rev> and --reason <text>"
    check cmdSuspect(ctx, "k7", some(hash), none(string), effects).isErr
    check cmdSuspect(ctx, "k7", some("nope"), some("r"), effects).error ==
      "'nope' names no commit here"
    check cmdSuspect(ctx, "k7", some("--all"), some("r"), effects).error ==
      "'--all' names no commit here"
    check cmdSuspect(ctx, "k7", some(hash), some("a\nb"), effects).error ==
      "reason: must be a single line"
    check effects.len == 0

  test "reopen drops the evidence":
    let repo = freshTaskRepo("life-reopen")
    discard taskIn(
      repo, "suspected", "evidence:\n  - commit: abc1234\n    reason: looks done\n"
    )
    var effects: Effects
    check cmdReopen(testContext(repo), "k7m2q", effects).isOk
    check effects[1] == say("k7m2q: suspected → open")
    check savedIn(effects).evidence.len == 0

  test "an unknown or ambiguous id":
    let repo = freshTaskRepo("life-unknown")
    discard taskIn(repo)
    var effects: Effects
    check cmdStart(testContext(repo), "zz", effects).error ==
      "no task with an id starting 'zz'"
    check cmdStart(testContext(repo), "k", effects).isErr

suite "done and drop":
  test "delete the file, from any status, and say so":
    for status in ["open", "active"]:
      let repo = freshTaskRepo("life-done-" & status)
      let path = taskIn(repo, status)
      createDir(repo / "src")
      var effects: Effects
      check cmdDone(testContext(repo / "src"), "k7m2q", effects).isOk
      check effects ==
        @[
          deleteAt(path),
          say(
            "k7m2q: done, deleted .tasks/k7m2q-old-slug.md; commit the deletion with the work"
          ),
        ]

  test "drop says dropped":
    let repo = freshTaskRepo("life-drop")
    let path = taskIn(
      repo, "suspected", "evidence:\n  - commit: abc1234\n    reason: looks done\n"
    )
    var effects: Effects
    check cmdDrop(testContext(repo), "k7", effects).isOk
    check effects[0] == deleteAt(path)
    check effects[1].text.startsWith("k7m2q: dropped, deleted .tasks/k7m2q-old-slug.md")

  test "a task that does not read can still be resolved, not closed":
    let repo = freshTaskRepo("life-broken")
    writeFile(repo / ".tasks" / "k7m2q-broken.md", "no frontmatter\n")
    var effects: Effects
    check cmdDone(testContext(repo), "k7m2q", effects).error.endsWith(
      "does not begin with a `---` line"
    )

suite "the lifecycle, end to end":
  test "add, start, suspect, reopen, done":
    let repo = freshTaskRepo("life-e2e")
    let id = nimject("add 'Walk the lifecycle'", repo).output.lastLine
    let path = repo / ".tasks" / id & "-walk-the-lifecycle.md"
    check nimject("start " & id, repo) == (id & ": open → active", 0)
    let hash = commitIn(repo)
    check nimject("suspect " & id & " --commit HEAD --reason 'it is done'", repo) ==
      (id & ": active → suspected", 0)
    check readTaskFile(path).get.evidence ==
      @[Evidence(commit: hash, reason: "it is done")]
    check nimject("reopen " & id, repo) == (id & ": suspected → open", 0)
    check nimject("done " & id, repo).code == 0
    check not fileExists(path)

  test "a refusal exits 1 and changes nothing":
    let repo = freshTaskRepo("life-e2e-refused")
    let path = taskIn(repo)
    let before = readFile(path)
    check nimject("reopen k7m2q", repo) == ("nimject: k7m2q is already open", 1)
    check nimject("suspect k7m2q --reason r", repo).code == 1
    check readFile(path) == before
