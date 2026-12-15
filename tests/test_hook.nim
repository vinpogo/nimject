import std/[json, os, sequtils, strutils, unittest]
import results
import effects
import commands/hook
import support

const
  Fixture = ProjectRoot / "tests" / "fixtures" / "claude-code-tasks.jsonl"
  TwoIds = @[@[20'u8, 7, 19, 2, 23], @[0'u8, 0, 0, 0, 1]] ## m7k2q, then 00001

proc input(event, cwd: string, transcript = ""): string =
  var node = %*{"session_id": "s1", "hook_event_name": event, "cwd": cwd}
  if transcript.len > 0:
    node["transcript_path"] = %transcript
  $node

const TodoTools = @[("CLAUDE_CODE_ENABLE_TODO_TOOLS", "1")]

proc hookFrom(workingDir, stdin: string, env = TodoTools): Result[Effects, string] =
  var effects: Effects
  ?cmdHook(testContext(workingDir, stdin, TwoIds, env), effects)
  ok(effects)

proc writeTask(repo, id, status: string) =
  writeFile(
    repo / ".tasks" / (id & "-t.md"),
    taskText().replace("id: k7m2q", "id: " & id).replace(
      "status: open", "status: " & status
    ),
  )

suite "nimject hook":
  test "SessionStart says how many tasks there are, by status":
    let repo = freshTaskRepo("hook-start")
    writeTask(repo, "k7m2q", "open")
    writeTask(repo, "m7k2q", "active")
    writeTask(repo, "00001", "open")
    check hookFrom(repo, input("SessionStart", repo)).get ==
      @[say("nimject: 3 tasks in .tasks: 2 open, 1 active. `nimject list` lists them.")]

  test "and when there are none":
    let repo = freshTaskRepo("hook-start-empty")
    check hookFrom(repo, input("SessionStart", repo)).get ==
      @[say("nimject: no tasks in .tasks.")]

  test "and files that do not read as tasks":
    let repo = freshTaskRepo("hook-start-unread")
    writeTask(repo, "k7m2q", "open")
    writeFile(repo / ".tasks" / "m7k2q-broken.md", "no frontmatter")
    check hookFrom(repo, input("SessionStart", repo)).get ==
      @[
        say(
          "nimject: 1 task in .tasks: 1 open. `nimject list` lists them. " &
            "1 file there does not read as a task; `nimject lint` says why."
        )
      ]

  test "and, unless the todo tools are turned on, to file undone work by hand":
    let repo = freshTaskRepo("hook-start-no-todo-tools")
    let byHand =
      "nimject: no tasks in .tasks. If you have no TaskCreate or TodoWrite tool, " &
      "no todo list is filed for you when the session ends: file work you leave " &
      "undone with `nimject add` before ending your turn."
    for env in [
      newSeq[(string, string)](),
      @[("CLAUDE_CODE_ENABLE_TODO_TOOLS", "0")],
      @[("CLAUDE_CODE_ENABLE_TODO_TOOLS", "")],
    ]:
      check hookFrom(repo, input("SessionStart", repo), env).get == @[say(byHand)]
    for value in ["1", "true", "TRUE", "yes", "on"]:
      check hookFrom(
        repo, input("SessionStart", repo), @[("CLAUDE_CODE_ENABLE_TODO_TOOLS", value)]
      ).get == @[say("nimject: no tasks in .tasks.")]

  test "SessionStart looks up the repository root once":
    let repo = freshTaskRepo("hook-start-once")
    let shims = freshDir("hook-start-once-shims")
    let calls = shims / "calls"
    writeFile(
      shims / "git",
      "#!/bin/sh\necho \"$*\" >> " & quoteShell(calls) & "\nexec " &
        quoteShell(findExe("git")) & " \"$@\"\n",
    )
    setFilePermissions(shims / "git", {fpUserRead, fpUserWrite, fpUserExec})
    let path = getEnv("PATH")
    putEnv("PATH", shims & PathSep & path)
    defer:
      putEnv("PATH", path)
    check nimject("hook", repo, input("SessionStart", repo)).code == 0
    check readFile(calls).splitLines.countIt("--show-toplevel" in it) == 1

  test "the task directory is found from the hook's cwd, not the working directory":
    let repo = freshTaskRepo("hook-cwd")
    createDir(repo / "src")
    writeTask(repo, "k7m2q", "open")
    let elsewhere = freshDir("hook-cwd-elsewhere")
    check hookFrom(elsewhere, input("SessionStart", repo / "src")).get ==
      @[say("nimject: 1 task in .tasks: 1 open. `nimject list` lists them.")]

  test "nothing at all where there is no task directory":
    let plain = freshDir("hook-no-repo")
    let repo = freshRepo("hook-no-task-dir")
    for event in ["SessionStart", "SessionEnd", "PreCompact"]:
      check hookFrom(plain, input(event, plain, Fixture)).get.len == 0
      check hookFrom(repo, input(event, repo, Fixture)).get.len == 0
      check hookFrom(plain, input(event, plain / "gone", Fixture)).get.len == 0

  test "SessionEnd and PreCompact harvest the transcript, saying on stderr what they filed":
    for event in ["SessionEnd", "PreCompact"]:
      let repo = freshTaskRepo("hook-harvest-" & event)
      let elsewhere = freshDir("hook-harvest-elsewhere")
      let effects = hookFrom(elsewhere, input(event, repo, Fixture)).get
      check effects.mapIt(it.kind) == @[ekWrite, ekWarn, ekWrite, ekWarn]
      check effects[0].path == repo / ".tasks" / "m7k2q-write-a-test-for-retries.md"
      check effects[1] == warn("m7k2q  Write a test for retries")

  test "refusals":
    let repo = freshTaskRepo("hook-refused")
    check hookFrom(repo, "").error.startsWith("hook input: not JSON")
    check hookFrom(repo, "[]").error == "hook input: not a JSON object"
    check hookFrom(repo, """{"cwd": "/"}""").error == "hook input: no hook_event_name"
    check hookFrom(repo, """{"hook_event_name": "SessionStart"}""").error ==
      "hook input: no cwd"
    check hookFrom(repo, input("Stop", repo)).error == "hook: nothing to do on Stop"
    check hookFrom(repo, input("SessionEnd", repo)).error ==
      "hook input: no transcript_path"

  test "end to end: a session starts, then ends":
    putEnv("CLAUDE_CODE_ENABLE_TODO_TOOLS", "1")
    let repo = freshTaskRepo("hook-e2e")
    check nimject("hook", repo, input("SessionStart", repo)) ==
      ("nimject: no tasks in .tasks.", 0)
    let ended = nimject("hook", repo, input("SessionEnd", repo, Fixture))
    check ended.code == 0
    check taskFiles(repo).len == 2
    check nimject("hook", repo, input("SessionStart", repo)) ==
      ("nimject: 2 tasks in .tasks: 2 open. `nimject list` lists them.", 0)
