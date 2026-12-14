import std/[json, options, os, sequtils, unittest]
import results
import effects
import commands/list
import core/[task, taskformat]
import support

proc writeTask(repo, id, title: string, status = stOpen, created = TestNow) =
  var task =
    Task(id: id, title: title, status: status, created: created, updated: created)
  if status == stSuspected:
    task.evidence = @[Evidence(commit: "abc", reason: "r")]
  writeFile(repo / ".tasks" / id & "-t.md", renderTask(task))

proc listIn(
    dir: string, statuses = none(string), json = false
): Result[Effects, string] =
  var effects: Effects
  ?cmdList(testContext(dir), statuses, json, effects)
  ok(effects)

proc said(effects: Effects): seq[string] =
  effects.filterIt(it.kind == ekSay).mapIt(it.text)

proc populated(name: string): string =
  result = freshTaskRepo(name)
  writeTask(result, "aaaaa", "Oldest", stActive, "2026-12-01T10:00:00Z")
  writeTask(result, "bbbbb", "Newest", stOpen, "2026-12-03T10:00:00Z")
  writeTask(result, "ccccc", "Tie, later id", stSuspected, "2026-12-02T10:00:00Z")
  writeTask(result, "cbbbb", "Tie, earlier id", stOpen, "2026-12-02T10:00:00Z")

suite "nimject list":
  test "every open task, newest first, ties by id":
    check listIn(populated("list-all")).get ==
      @[
        say("bbbbb  open       Newest"),
        say("cbbbb  open       Tie, earlier id"),
        say("ccccc  suspected  Tie, later id"),
        say("aaaaa  active     Oldest"),
      ]

  test "only the statuses asked for":
    let repo = populated("list-status")
    check listIn(repo, some("active")).get.said == @["aaaaa  active     Oldest"]
    check listIn(repo, some("suspected, active")).get.said ==
      @["ccccc  suspected  Tie, later id", "aaaaa  active     Oldest"]

  test "an unknown status is refused":
    check listIn(populated("list-bad-status"), some("open,done")).error ==
      "'done' is not a status; one of open, active, suspected"

  test "none to list":
    check listIn(freshTaskRepo("list-empty")).get == @[say("No tasks.")]

  test "files that do not read as a task are warned about, the rest listed":
    let repo = freshTaskRepo("list-broken")
    writeTask(repo, "aaaaa", "Fine")
    writeFile(repo / ".tasks" / "k7abc-broken.md", "no frontmatter\n")
    writeFile(repo / ".tasks" / "notes.md", "not named like a task: ignored")
    check listIn(repo).get ==
      @[
        warn("skipped .tasks/k7abc-broken.md: does not begin with a `---` line"),
        say("aaaaa  open       Fine"),
      ]

  test "without a task directory":
    check listIn(freshRepo("list-no-dir")).error ==
      "no task directory here or above; run `nimject init` to create one"

suite "nimject list --json":
  test "one array of tasks, each with its path from the repository root":
    let repo = populated("list-json")
    createDir(repo / "sub")
    let effects = listIn(repo / "sub", json = true).get
    check effects.len == 1
    let tasks = parseJson(effects[0].text)
    check tasks.len == 4
    check tasks[0]["id"].getStr == "bbbbb"
    check tasks[0]["path"].getStr == ".tasks/bbbbb-t.md"
    check tasks[0]["title"].getStr == "Newest"
    check tasks[2]["evidence"][0]["commit"].getStr == "abc"

  test "an empty array, and warnings still apart":
    let repo = freshTaskRepo("list-json-empty")
    writeFile(repo / ".tasks" / "k7abc-broken.md", "no frontmatter\n")
    let effects = listIn(repo, json = true).get
    check effects.len == 2
    check effects[0].kind == ekWarn
    check effects[1] == say("[]")

suite "nimject list, end to end":
  test "lines for people, JSON alone on stdout for machines":
    let repo = populated("list-e2e")
    writeFile(repo / ".tasks" / "k7abc-broken.md", "no frontmatter\n")
    let listed = nimject("list --status open", repo)
    check listed.code == 0
    check listed.output ==
      "skipped .tasks/k7abc-broken.md: does not begin with a `---` line\n" &
      "bbbbb  open       Newest\ncbbbb  open       Tie, earlier id"
    let json = nimject("list --json 2>/dev/null", repo)
    check json.code == 0
    check parseJson(json.output).len == 4
