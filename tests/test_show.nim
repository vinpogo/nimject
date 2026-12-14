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
    check showIn(repo, "k7").get == @[say(raw.strip(leading = false, chars = {'\n'}))]
    check showIn(repo, "k7m2q").get == showIn(repo, "k7").get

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

  test "an id that names no task, or more than one":
    let repo = freshTaskRepo("show-refused")
    writeFile(repo / ".tasks" / "k7m2q-t.md", taskText())
    writeFile(repo / ".tasks" / "k7abc-t.md", taskText().replace("k7m2q", "k7abc"))
    check showIn(repo, "zz").error == "no task with an id starting 'zz'"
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

  test "an unknown id exits 1 with the reason":
    check nimject("show zz", freshTaskRepo("show-e2e-unknown")) ==
      ("nimject: no task with an id starting 'zz'", 1)
