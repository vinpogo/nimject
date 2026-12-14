import std/[json, options, os, strutils, unittest]
import results
import effects
import gitutils
import commands/reconcile
import support

proc reconcileIn(dir: string, asJson = false): Result[Effects, string] =
  var effects: Effects
  ?cmdReconcile(testContext(dir), asJson, effects)
  ok(effects)

proc reportIn(dir: string): string =
  ## What reconcile says on stdout.
  let effects = reconcileIn(dir).get
  check effects[^1].kind == ekSay
  effects[^1].text

proc jsonIn(dir: string): JsonNode =
  parseJson(reconcileIn(dir, asJson = true).get[^1].text)

proc addTask(repo, id, extra: string) =
  ## A task created at 2026-12-14T13:02:11Z, with `extra` frontmatter lines.
  writeFile(
    repo / ".tasks" / id & "-t.md",
    taskText(extra).replace("k7m2q", id).replace("title: T", "title: Task " & id),
  )

suite "reading git log":
  test "commits, their files and sizes, whatever the subject holds":
    let output =
      "\0aaaa111\x1faaaa\x1f1797256800\x1ffix: tab\there\x1fand separator\0" &
      "\n3\t1\tsrc/a b.nim\0-\t-\tlogo.png\0" &
      "\0bbbb222\x1fbbbb\x1f1797240000\x1finit\0" & "\n1\t0\tREADME.md\0"
    let commits = parseLog(output)
    check commits.len == 2
    check commits[0].hash == "aaaa111"
    check commits[0].shortHash == "aaaa"
    check commits[0].time == 1797256800
    check commits[0].subject == "fix: tab\there\x1fand separator"
    check commits[0].files ==
      @[
        FileChange(path: "src/a b.nim", added: some(3), deleted: some(1)),
        FileChange(path: "logo.png", added: none(int), deleted: none(int)),
      ]
    check commits[1].files ==
      @[FileChange(path: "README.md", added: some(1), deleted: some(0))]

  test "no commits":
    check parseLog("").len == 0

  test "pathspecs: globs from the root, the task directory left out":
    check pathspecsFor(@["src/a.nim", "**/*.md"], ".tasks") ==
      @[":(top,glob)src/a.nim", ":(top,glob)**/*.md", ":(top,exclude).tasks"]

suite "nimject reconcile":
  test "commits since the task was created, to the second, newest first":
    let repo = freshTaskRepo("reconcile-since")
    discard commitAt(repo, "2026-12-14T12:00:00Z", "before", {"src/a.nim": "1\n"})
    let atCreation =
      commitAt(repo, "2026-12-14T13:02:11Z", "at creation", {"src/a.nim": "1\n2\n"})
    let after = commitAt(
      repo, "2026-12-14T15:00:00Z", "after", {"src/a.nim": "2\n", "src/b.nim": "b\n"}
    )
    addTask(repo, "k7m2q", "related:\n  - src/a.nim\n")
    let tasks = jsonIn(repo)["tasks"]
    check tasks.len == 1
    let commits = tasks[0]["commits"]
    check commits.len == 2
    check commits[0]["commit"].getStr == after
    check commits[0]["date"].getStr == "2026-12-14T15:00:00Z"
    check commits[0]["subject"].getStr == "after"
    check commits[0]["files"] == %*[{"path": "src/a.nim", "added": 0, "deleted": 1}]
    check commits[0]["added"].getInt == 0
    check commits[0]["deleted"].getInt == 1
    check commits[1]["commit"].getStr == atCreation

  test "globs and directories, matched from the repository root":
    let repo = freshTaskRepo("reconcile-globs")
    discard commitAt(
      repo,
      "2026-12-14T14:00:00Z",
      "spread",
      {
        "README.md": "r\n",
        "docs/guide.md": "g\n",
        "src/deep/x.ts": "x\n",
        "src/y.nim": "y\n",
        "lib/z.ts": "z\n",
      },
    )
    addTask(repo, "aaaaa", "related:\n  - \"*.md\"\n")
    addTask(repo, "bbbbb", "related:\n  - src/**/*.ts\n")
    addTask(repo, "ccccc", "related:\n  - src\n")
    let tasks = jsonIn(repo)["tasks"]
    proc filesOf(i: int): seq[string] =
      for file in tasks[i]["commits"][0]["files"]:
        result.add(file["path"].getStr)

    check filesOf(0) == @["README.md"]
    check filesOf(1) == @["src/deep/x.ts"]
    check filesOf(2) == @["src/deep/x.ts", "src/y.nim"]

  test "commits that only touch the task directory are left out":
    let repo = freshTaskRepo("reconcile-taskdir")
    discard
      commitAt(repo, "2026-12-14T14:00:00Z", "tasks only", {".tasks/x.txt": "t\n"})
    discard commitAt(
      repo, "2026-12-14T15:00:00Z", "both", {".tasks/x.txt": "t2\n", "src/a.nim": "a\n"}
    )
    addTask(repo, "k7m2q", "related:\n  - \"**\"\n")
    let commits = jsonIn(repo)["tasks"][0]["commits"]
    check commits.len == 1
    check commits[0]["subject"].getStr == "both"
    check commits[0]["files"].len == 1

  test "tasks without related paths are reported apart":
    let repo = freshTaskRepo("reconcile-apart")
    discard commitAt(repo, "2026-12-14T14:00:00Z", "work", {"src/a.nim": "a\n"})
    addTask(repo, "aaaaa", "related:\n  - src/a.nim\n")
    addTask(repo, "bbbbb", "")
    let report = jsonIn(repo)
    check report["tasks"].len == 1
    check report["without_related"].len == 1
    check report["without_related"][0]["id"].getStr == "bbbbb"
    check report["without_related"][0]["path"].getStr == ".tasks/bbbbb-t.md"
    check reportIn(repo).endsWith(
      "Without related paths, judge by title:\n  bbbbb open  Task bbbbb"
    )

  test "the plain report, made for an agent to read":
    let repo = freshTaskRepo("reconcile-text")
    let hash = commitAt(
      repo,
      "2026-12-14T14:00:00Z",
      "fix: retry",
      {"src/a.nim": "a\nb\n", "logo.png": "\0\x01"},
    )
    addTask(
      repo, "k7m2q", "related:\n  - src/a.nim\n  - logo.png\ndone_when:\n  - retries\n"
    )
    let short = hash[0 ..< 7]
    check reportIn(repo).replace(short & " ", "<short> ") == """k7m2q open  Task k7m2q
  .tasks/k7m2q-t.md, created 2026-12-14T13:02:11Z
  related: src/a.nim, logo.png
  done when: retries
  1 commit since created:
    <short> 2026-12-14T14:00:00Z  fix: retry  (+2 -0 in 2 files)
      logo.png binary
      src/a.nim +2 -0"""

  test "a repository without commits has no history yet":
    let repo = freshTaskRepo("reconcile-empty")
    addTask(repo, "k7m2q", "related:\n  - src\n")
    check "  no commits since created" in reportIn(repo)
    check jsonIn(repo)["tasks"][0]["commits"].len == 0

  test "related paths that leave the repository are refused; the rest still report":
    let repo = freshTaskRepo("reconcile-refused")
    discard commitAt(repo, "2026-12-14T14:00:00Z", "work", {"src/a.nim": "a\n"})
    addTask(repo, "aaaaa", "related:\n  - src\n  - ../outside\n")
    addTask(repo, "bbbbb", "related:\n  - src\n")
    addTask(repo, "ccccc", "related:\n  - /etc\n")
    let tasks = jsonIn(repo)["tasks"]
    check tasks[0]["error"].getStr ==
      "related: '../outside' is not a path from the repository root"
    check tasks[0]["commits"].len == 0
    check tasks[1]["error"].kind == JNull
    check tasks[1]["commits"].len == 1
    check tasks[2]["error"].getStr ==
      "related: '/etc' is not a path from the repository root"
    check "  history unreadable: related: '../outside' is not a path from the repository root" in
      reportIn(repo)

  test "files that do not read as tasks are warned about":
    let repo = freshTaskRepo("reconcile-broken")
    writeFile(repo / ".tasks" / "k7abc-broken.md", "no frontmatter\n")
    addTask(repo, "k7m2q", "")
    let effects = reconcileIn(repo).get
    check effects[0] ==
      warn(repo / ".tasks" / "k7abc-broken.md" & ": does not begin with a `---` line")
    check "k7m2q open  Task k7m2q" in effects[^1].text

  test "nothing open, and nothing changed":
    let repo = freshTaskRepo("reconcile-none")
    check reconcileIn(repo).get == @[say("No open tasks.")]
    check jsonIn(repo) == %*{"tasks": [], "without_related": []}

  test "without a task directory":
    check reconcileIn(freshRepo("reconcile-no-dir")).error ==
      "no task directory here or above; run `nimject init` to create one"

suite "nimject reconcile, end to end":
  test "--json prints one document and changes no file":
    let repo = freshTaskRepo("reconcile-e2e")
    discard commitAt(repo, "2026-12-14T14:00:00Z", "work", {"src/a.nim": "a\n"})
    addTask(repo, "k7m2q", "related:\n  - src/a.nim\n")
    let before = readFile(repo / ".tasks" / "k7m2q-t.md")
    let ran = nimject("reconcile --json", repo)
    check ran.code == 0
    check parseJson(ran.output)["tasks"][0]["commits"][0]["subject"].getStr == "work"
    check readFile(repo / ".tasks" / "k7m2q-t.md") == before
