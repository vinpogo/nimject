import std/[options, os, sequtils, strutils, unittest]
import results
import effects
import commands/harvest
import core/[task, taskformat]
import support

const
  Fixture = ProjectRoot / "tests" / "fixtures" / "claude-code-tasks.jsonl"
  TwoIds = @[@[20'u8, 7, 19, 2, 23], @[0'u8, 0, 0, 0, 1]] ## m7k2q, then 00001

proc harvestIn(dir: string, transcript = some(Fixture)): Result[Effects, string] =
  var effects: Effects
  ?cmdHarvest(testContext(dir, draws = TwoIds), transcript, effects)
  ok(effects)

proc apply(effects: Effects) =
  check perform(effects).isOk

proc filed(repo: string): string =
  repo / ".git" / "nimject" / "filed"

suite "nimject harvest":
  test "every unfinished todo of the latest list becomes an open task":
    let repo = freshTaskRepo("harvest-fixture")
    let effects = harvestIn(repo).get
    check effects.mapIt(it.kind) ==
      @[ekCreateDirectory, ekWrite, ekWrite, ekSay, ekWrite, ekWrite, ekSay]
    check effects[0] == createDirectory(filed(repo))
    check effects[1].path == repo / ".tasks" / "m7k2q-write-a-test-for-retries.md"
    check effects[2] ==
      writeTo(filed(repo) / "claude-code%3Atoolu_fixture_create_2", TestNow & "\n")
    check effects[3] == say("m7k2q  Write a test for retries")
    check effects[4].path ==
      repo / ".tasks" / "00001-benchmark-the-retry-loop-under-load.md"
    check effects[5] ==
      writeTo(filed(repo) / "claude-code%3Atoolu_fixture_create_5", TestNow & "\n")
    check effects[6] == say("00001  Benchmark the retry loop under load")
    check parseTask(effects[4].text).get ==
      Task(
        id: "00001",
        title: "Benchmark the retry loop under load",
        status: stOpen,
        created: TestNow,
        updated: TestNow,
        source: srcHarvest,
        origin: some("claude-code:toolu_fixture_create_5"),
        body: "Compare with and without backoff.\n",
      )

  test "a todo filed and still open is not filed again":
    let repo = freshTaskRepo("harvest-twice")
    apply(harvestIn(repo).get)
    check harvestIn(repo).get ==
      @[warn("nothing to harvest: every unfinished todo is filed already")]

  test "nor after its task was closed":
    let repo = freshTaskRepo("harvest-closed")
    apply(harvestIn(repo).get)
    discard commitAt(repo, "2026-12-14T13:05:00Z", "chore: file todos", [])
    for path in taskFiles(repo):
      removeFile(path)
    discard commitAt(repo, "2026-12-14T13:06:00Z", "feat: do them", [])
    check harvestIn(repo).get.written.len == 0

  test "nor after its task was closed and not committed yet":
    let repo = freshTaskRepo("harvest-closed-uncommitted")
    apply(harvestIn(repo).get)
    for path in taskFiles(repo):
      removeFile(path)
    check harvestIn(repo).get ==
      @[warn("nothing to harvest: every unfinished todo is filed already")]

  test "a closed task's origin is all that keeps its todo from coming back":
    let repo = freshTaskRepo("harvest-other-closed")
    discard commitAt(
      repo,
      "2026-12-14T13:05:00Z",
      "chore: file one",
      [(".tasks/k7m2q-t.md", taskText("origin: claude-code:toolu_fixture_create_2\n"))],
    )
    removeFile(repo / ".tasks" / "k7m2q-t.md")
    discard commitAt(repo, "2026-12-14T13:06:00Z", "feat: close it", [])
    let written = harvestIn(repo).get.tasksWritten
    check written.len == 1
    check parseTask(written[0].text).get.origin ==
      some("claude-code:toolu_fixture_create_5")

  test "a transcript path is read from the working directory":
    let repo = freshTaskRepo("harvest-relative")
    createDir(repo / "src")
    copyFile(Fixture, repo / "src" / "session.jsonl")
    check harvestIn(repo / "src", some("session.jsonl")).get.tasksWritten.len == 2

  test "refusals":
    let repo = freshTaskRepo("harvest-refused")
    check harvestIn(repo, none(string)).error == "harvest needs --transcript <path>"
    let missing = repo / "missing.jsonl"
    check harvestIn(repo, some(missing)).isErr
    check harvestIn(repo, some(missing)).error.startsWith(missing & ": ")

  test "a todo without a subject is said, not filed":
    let repo = freshTaskRepo("harvest-no-subject")
    writeFile(
      repo / "session.jsonl",
      """{"type": "assistant", "message": {"content": [{"type": "tool_use", "id": "c1", "name": "TaskCreate", "input": {"subject": " "}}]}}""" &
        "\n" &
        """{"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": "c1", "content": "Task #1 created successfully: "}]}}""",
    )
    check harvestIn(repo, some(repo / "session.jsonl")).get ==
      @[
        warn("claude-code:c1: a todo without a subject, not filed"),
        warn("nothing to harvest: every unfinished todo is filed already"),
      ]

  test "end to end: twice over the same transcript":
    let repo = freshTaskRepo("harvest-e2e")
    let first = nimject("harvest --transcript " & Fixture, repo)
    check first.code == 0
    check taskFiles(repo).len == 2
    let second = nimject("harvest -t " & Fixture, repo)
    check second == ("nothing to harvest: every unfinished todo is filed already", 0)
    check taskFiles(repo).len == 2
