import std/[json, os, strutils, unittest]
import results
import effects
import commands/show
import support

proc showIn(dir, reference: string, json = false): Result[Effects, string] =
  var effects: Effects
  ?cmdShow(testContext(dir), reference, json, effects)
  ok(effects)

suite "nimject show":
  test "the file as it is, found by a prefix of its id":
    let repo = freshTaskRepo("show-prefix")
    let raw = taskText("done_when: [ edited, by hand ]\n", "## Why\nBecause.\n")
    writeFile(repo / ".tasks" / "k7m2q-t.md", raw)
    check showIn(repo, "k7").get == @[print(raw)]
    check showIn(repo, "k7m2q").get == showIn(repo, "k7").get

  test "the file byte for byte, however many newlines it ends with":
    let repo = freshTaskRepo("show-newlines")
    for body in ["b", "b\n", "b\n\n\n"]:
      let raw = taskText(body = body)
      writeFile(repo / ".tasks" / "k7m2q-t.md", raw)
      check showIn(repo, "k7m2q").get == @[print(raw)]

  test "as JSON, with its path from the repository root":
    let repo = freshTaskRepo("show-json")
    writeFile(repo / ".tasks" / "k7m2q-t.md", taskText(body = "b\n"))
    createDir(repo / "sub")
    let effects = showIn(repo / "sub", "k7m", json = true).get
    check effects.len == 1
    let task = parseJson(effects[0].text)
    check task["id"].getStr == "k7m2q"
    check task["path"].getStr == ".tasks/k7m2q-t.md"
    check task["body"].getStr == "b\n"
    check task["origin"].kind == JNull
    check task["closed"].kind == JNull

  test "an id that names no task, or more than one":
    let repo = freshTaskRepo("show-refused")
    writeFile(repo / ".tasks" / "k7m2q-t.md", taskText())
    writeFile(repo / ".tasks" / "k7abc-t.md", taskText().replace("k7m2q", "k7abc"))
    check showIn(repo, "zz").error == "no task with an id starting 'zz', open or closed"
    check showIn(repo, "k7").error == "'k7' is ambiguous: k7abc-t.md, k7m2q-t.md"
    check showIn(repo, "k").error == "'k': give an id, or at least 2 characters of one"

  test "a task that does not read says why":
    let repo = freshTaskRepo("show-broken")
    writeFile(repo / ".tasks" / "k7abc-broken.md", "no frontmatter\n")
    check showIn(repo, "k7a").error ==
      repo / ".tasks" / "k7abc-broken.md" & ": does not begin with a `---` line"

suite "nimject show, end to end":
  test "the file added comes back byte for byte":
    let repo = freshTaskRepo("show-e2e")
    let added =
      nimject("add -", repo, "---\ntitle: Shown\nrelated: [a]\n---\n## Why\nX.\n")
    let id = added.output.lastLine
    let shown = nimject("show " & id, repo)
    check shown.code == 0
    check shown.output & "\n" == readFile(taskFiles(repo)[0])

  test "a file ending in several newlines, or none, comes back byte for byte":
    let repo = freshTaskRepo("show-e2e-newlines")
    for body in ["b", "b\n\n\n"]:
      writeFile(repo / ".tasks" / "k7m2q-t.md", taskText(body = body))
      check nimjectStdout(@["show", "k7m2q"], repo) == taskText(body = body)
      check nimjectStdout(@["--dry-run", "show", "k7m2q"], repo) == taskText(
        body = body
      )

  test "an unknown id exits 1 with the reason":
    check nimject("show zz", freshTaskRepo("show-e2e-unknown")) ==
      ("nimject: no task with an id starting 'zz', open or closed", 1)

const NoFiles: seq[(string, string)] = @[]

suite "nimject show, closed tasks":
  proc closedRepo(name: string): string =
    ## k7m2q added, then deleted by "fix: close k7m2q".
    result = freshTaskRepo(name)
    discard commitAt(
      result,
      "2026-12-14T12:00:00Z",
      "feat: file k7m2q",
      {".tasks/k7m2q-t.md": taskText(body = "## Why\nKept.\n")},
    )
    removeFile(result / ".tasks" / "k7m2q-t.md")

  test "the file as it was, and the commit that closed it on stderr":
    let repo = closedRepo("show-closed")
    let closing = commitAt(repo, "2026-12-14T13:00:00Z", "fix: close k7m2q", NoFiles)
    check showIn(repo, "k7m").get ==
      @[
        print(taskText(body = "## Why\nKept.\n")),
        warn(
          "k7m2q: closed in " & closing[0 ..< 7] &
            " on 2026-12-14T13:00:00Z: fix: close k7m2q"
        ),
      ]

  test "as JSON, with the path it had and the closing commit":
    let repo = closedRepo("show-closed-json")
    let closing = commitAt(repo, "2026-12-14T13:00:00Z", "fix: close k7m2q", NoFiles)
    let task = parseJson(showIn(repo, "k7m2q", json = true).get[0].text)
    check task["id"].getStr == "k7m2q"
    check task["body"].getStr == "## Why\nKept.\n"
    check task["path"].getStr == ".tasks/k7m2q-t.md"
    check task["closed"] ==
      %*{
        "commit": closing, "date": "2026-12-14T13:00:00Z", "subject": "fix: close k7m2q"
      }

  test "an open task comes first; history only when no open id matches":
    let repo = closedRepo("show-closed-open-first")
    discard commitAt(
      repo,
      "2026-12-14T13:00:00Z",
      "fix: close k7m2q, file k7abc",
      {".tasks/k7abc-t.md": taskText().replace("k7m2q", "k7abc")},
    )
    check showIn(repo, "k7").get.len == 1
    check showIn(repo, "k7").get[0].text.contains("id: k7abc")
    check showIn(repo, "k7m").get.len == 2

  test "an id closed more than once shows its latest closing":
    let repo = closedRepo("show-closed-twice")
    discard commitAt(repo, "2026-12-14T13:00:00Z", "fix: close k7m2q", NoFiles)
    discard commitAt(
      repo,
      "2026-12-14T14:00:00Z",
      "revert: bring k7m2q back",
      {".tasks/k7m2q-t.md": taskText(body = "Second life.\n")},
    )
    removeFile(repo / ".tasks" / "k7m2q-t.md")
    discard commitAt(repo, "2026-12-14T15:00:00Z", "fix: close k7m2q again", NoFiles)
    let effects = showIn(repo, "k7m2q").get
    check effects[0].text.endsWith("Second life.\n")
    check effects[1].text.endsWith("fix: close k7m2q again")

  test "the file as it was, however many newlines it ended with":
    for (name, body) in [("none", "b"), ("several", "b\n\n\n")]:
      let repo = freshTaskRepo("show-closed-newlines-" & name)
      discard commitAt(
        repo,
        "2026-12-14T12:00:00Z",
        "feat: file k7m2q",
        {".tasks/k7m2q-t.md": taskText(body = body)},
      )
      removeFile(repo / ".tasks" / "k7m2q-t.md")
      discard commitAt(repo, "2026-12-14T13:00:00Z", "fix: close k7m2q", NoFiles)
      check showIn(repo, "k7m2q").get[0] == print(taskText(body = body))
      check nimjectStdout(@["show", "k7m2q"], repo) == taskText(body = body)

  test "a prefix that several closed tasks share":
    let repo = closedRepo("show-closed-ambiguous")
    discard commitAt(
      repo,
      "2026-12-14T12:30:00Z",
      "feat: file k7abc",
      {".tasks/k7abc-t.md": taskText().replace("k7m2q", "k7abc")},
    )
    removeFile(repo / ".tasks" / "k7abc-t.md")
    discard commitAt(repo, "2026-12-14T13:00:00Z", "fix: close both", NoFiles)
    check showIn(repo, "k7").error ==
      "'k7' is ambiguous among closed tasks: k7abc, k7m2q"
    check showIn(repo, "k7a").get.len == 2

  test "only files named like a task count, and a prefix is never a pattern":
    let repo = freshTaskRepo("show-closed-misnamed")
    discard
      commitAt(repo, "2026-12-14T12:00:00Z", "add", {".tasks/k7m2q.md": taskText()})
    removeFile(repo / ".tasks" / "k7m2q.md")
    discard commitAt(repo, "2026-12-14T13:00:00Z", "delete", NoFiles)
    check showIn(repo, "k7").error == "no task with an id starting 'k7', open or closed"
    check showIn(repo, "k*").error == "no task with an id starting 'k*', open or closed"

  test "a closed file that does not read as a task says why, and where":
    let repo = freshTaskRepo("show-closed-broken")
    discard commitAt(
      repo, "2026-12-14T12:00:00Z", "add", {".tasks/k7m2q-t.md": "no frontmatter\n"}
    )
    removeFile(repo / ".tasks" / "k7m2q-t.md")
    let closing = commitAt(repo, "2026-12-14T13:00:00Z", "delete", NoFiles)
    check showIn(repo, "k7").error ==
      ".tasks/k7m2q-t.md before " & closing[0 ..< 7] &
      ": does not begin with a `---` line"

  test "a task directory below the repository root":
    let repo = freshRepo("show-closed-nested")
    createDir(repo / "app" / ".tasks")
    discard commitAt(
      repo, "2026-12-14T12:00:00Z", "add", {"app/.tasks/k7m2q-t.md": taskText()}
    )
    removeFile(repo / "app" / ".tasks" / "k7m2q-t.md")
    discard commitAt(repo, "2026-12-14T13:00:00Z", "close", NoFiles)
    let task = parseJson(showIn(repo / "app", "k7", json = true).get[0].text)
    check task["path"].getStr == "app/.tasks/k7m2q-t.md"

suite "nimject show, closed tasks end to end":
  test "add, commit, done, commit, show":
    let repo = freshTaskRepo("show-closed-e2e")
    let id = nimject("add 'Closed one'", repo).output.lastLine
    let path = taskFiles(repo)[0]
    let raw = readFile(path)
    discard commitAt(repo, "2026-12-14T12:00:00Z", "feat: file it", NoFiles)
    check nimject("done " & id, repo).code == 0
    discard commitAt(repo, "2026-12-14T13:00:00Z", "fix: close it", NoFiles)
    let shown = nimject("show " & id[0 ..< 3], repo)
    check shown.code == 0
    check shown.output.startsWith(raw)
    check shown.output.endsWith("on 2026-12-14T13:00:00Z: fix: close it")
