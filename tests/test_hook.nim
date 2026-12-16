import std/[algorithm, json, os, sequtils, strutils, unittest]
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
      check effects.filterIt(it.kind in {ekSay, ekWarn}) ==
        @[
          warn("m7k2q  Write a test for retries"),
          warn("00001  Benchmark the retry loop under load"),
        ]
      check effects.tasksWritten.mapIt(it.path) ==
        @[
          repo / ".tasks" / "m7k2q-write-a-test-for-retries.md",
          repo / ".tasks" / "00001-benchmark-the-retry-loop-under-load.md",
        ]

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

proc toolInput(
    cwd, tool: string, input, response: JsonNode, callId = "toolu_1", session = "s1"
): string =
  $(
    %*{
      "session_id": session,
      "hook_event_name": "PostToolUse",
      "cwd": cwd,
      "tool_name": tool,
      "tool_input": input,
      "tool_response": response,
      "tool_use_id": callId,
    }
  )

proc created(cwd, todoId, subject: string, callId = "toolu_1"): string =
  toolInput(
    cwd,
    "TaskCreate",
    %*{"subject": subject, "description": "Why it matters."},
    %*{"task": {"id": todoId, "subject": subject}},
    callId,
  )

proc updated(cwd, todoId: string, change: JsonNode): string =
  var input = change
  input["taskId"] = %todoId
  toolInput(cwd, "TaskUpdate", input, %*{"success": true, "taskId": todoId})

proc hookDone(repo, stdin: string): Effects =
  ## The hook run from `repo`, the changes it queued made.
  result = hookFrom(repo, stdin).get
  check perform(result.written).isOk

proc recordOf(repo, todoId: string): string =
  repo / ".git" / "nimject" / "todos" / ("s1." & todoId & ".json")

suite "nimject hook on PostToolUse":
  test "a new todo becomes an open task, and nimject remembers what it wrote":
    let repo = freshTaskRepo("capture-create")
    let effects = hookFrom(repo, created(repo, "1", "Write the  retry\ntest")).get
    let path = repo / ".tasks" / "m7k2q-write-the-retry-test.md"
    let text =
      "---\nid: m7k2q\ntitle: Write the retry test\nstatus: open\n" & "created: " &
      TestNow & "\nupdated: " & TestNow & "\nsource: harvest\n" &
      "origin: claude-code:toolu_1\n---\nWhy it matters.\n"
    check effects ==
      @[
        writeTo(path, text),
        createDirectory(repo / ".git" / "nimject" / "todos"),
        writeTo(
          recordOf(repo, "1"),
          $(%*{"task": ".tasks/m7k2q-write-the-retry-test.md", "written": text}) & "\n",
        ),
        createDirectory(repo / ".git" / "nimject" / "filed"),
        writeTo(
          repo / ".git" / "nimject" / "filed" / "claude-code%3Atoolu_1", TestNow & "\n"
        ),
        warn("m7k2q  Write the retry test"),
      ]

  test "the same todo is not filed twice":
    let repo = freshTaskRepo("capture-twice")
    discard hookDone(repo, created(repo, "1", "A"))
    check hookFrom(repo, created(repo, "1", "A")).get.len == 0

  test "a todo without a subject is not filed":
    let repo = freshTaskRepo("capture-no-subject")
    check hookFrom(repo, created(repo, "1", " ")).get ==
      @[warn("claude-code:toolu_1: a todo without a subject, not filed")]

  test "in progress, the task is active; pending again, open":
    let repo = freshTaskRepo("capture-status")
    discard hookDone(repo, created(repo, "1", "A"))
    discard hookDone(repo, updated(repo, "1", %*{"status": "in_progress"}))
    check readFile(taskFiles(repo)[0]).contains("status: active\n")
    discard hookDone(repo, updated(repo, "1", %*{"status": "pending"}))
    check readFile(taskFiles(repo)[0]).contains("status: open\n")

  test "a new subject or description changes the task, not its file name":
    let repo = freshTaskRepo("capture-rename")
    discard hookDone(repo, created(repo, "1", "A"))
    discard hookDone(
      repo, updated(repo, "1", %*{"subject": "B", "description": "Another reason."})
    )
    check taskFiles(repo) == @[repo / ".tasks" / "m7k2q-a.md"]
    let text = readFile(taskFiles(repo)[0])
    check "title: B\n" in text
    check text.endsWith("---\nAnother reason.\n")

  test "an update that changes nothing writes nothing":
    let repo = freshTaskRepo("capture-no-change")
    discard hookDone(repo, created(repo, "1", "A"))
    check hookFrom(repo, updated(repo, "1", %*{"activeForm": "Doing A"})).get.len == 0

  test "a todo completed or deleted takes its task file with it":
    for status in ["completed", "deleted"]:
      let repo = freshTaskRepo("capture-" & status)
      discard hookDone(repo, created(repo, "1", "A"))
      let path = taskFiles(repo)[0]
      check hookDone(repo, updated(repo, "1", %*{"status": status})) ==
        @[
          deleteAt(path),
          deleteAt(recordOf(repo, "1")),
          warn("m7k2q  A: its todo is done or deleted"),
        ]
      check taskFiles(repo).len == 0
      check not fileExists(recordOf(repo, "1"))

  test "a task file changed by someone else is left alone from then on":
    let repo = freshTaskRepo("capture-edited")
    discard hookDone(repo, created(repo, "1", "A"))
    let path = taskFiles(repo)[0]
    writeFile(path, readFile(path) & "A note.\n")
    check hookDone(repo, updated(repo, "1", %*{"status": "in_progress"})) ==
      @[deleteAt(recordOf(repo, "1"))]
    check hookFrom(repo, updated(repo, "1", %*{"status": "completed"})).get.len == 0
    check readFile(path).endsWith("A note.\n")

  test "a task file gone is not brought back":
    let repo = freshTaskRepo("capture-gone")
    discard hookDone(repo, created(repo, "1", "A"))
    removeFile(taskFiles(repo)[0])
    check hookDone(repo, updated(repo, "1", %*{"status": "in_progress"})) ==
      @[deleteAt(recordOf(repo, "1"))]
    check taskFiles(repo).len == 0

  test "todos nimject did not file, and other tools, are not touched":
    let repo = freshTaskRepo("capture-unknown")
    writeTask(repo, "k7m2q", "open")
    check hookFrom(repo, updated(repo, "1", %*{"status": "completed"})).get.len == 0
    check hookFrom(repo, toolInput(repo, "Bash", %*{"command": "ls"}, %*{})).get.len == 0

  test "nothing where there is no task directory":
    let repo = freshRepo("capture-no-task-dir")
    check hookFrom(repo, created(repo, "1", "A")).get.len == 0

  test "harvest at the end files only what was not filed already":
    let repo = freshTaskRepo("capture-then-harvest")
    discard hookDone(
      repo, created(repo, "2", "Write a test for retries", "toolu_fixture_create_2")
    )
    let effects = hookDone(repo, input("SessionEnd", repo, Fixture))
    check effects.tasksWritten.len == 1
    check taskFiles(repo).len == 2

  test "nor what was filed and closed since, committed or not":
    let repo = freshTaskRepo("capture-closed-then-harvest")
    discard hookDone(
      repo, created(repo, "2", "Write a test for retries", "toolu_fixture_create_2")
    )
    removeFile(taskFiles(repo)[0])
    let effects = hookDone(repo, input("SessionEnd", repo, Fixture))
    check effects.tasksWritten.mapIt(it.path) ==
      @[repo / ".tasks" / "m7k2q-benchmark-the-retry-loop-under-load.md"]

  test "SessionStart drops the records of task files no longer nimject's":
    let repo = freshTaskRepo("capture-tidy-records")
    discard hookDone(repo, created(repo, "1", "A", "toolu_1"))
    discard hookDone(repo, created(repo, "2", "B", "toolu_2"))
    let (a, b) = (repo / ".tasks" / "m7k2q-a.md", repo / ".tasks" / "00001-b.md")
    check taskFiles(repo).len == 2
    writeFile(b, readFile(b) & "A note.\n")
    writeFile(recordOf(repo, "3"), "not a record")
    let start = input("SessionStart", repo)
    check hookDone(repo, start).written ==
      @[deleteAt(recordOf(repo, "2")), deleteAt(recordOf(repo, "3"))]
    check hookFrom(repo, start).get.written.len == 0
    removeFile(a)
    check hookDone(repo, start).written == @[deleteAt(recordOf(repo, "1"))]
    check fileExists(b)

  test "and the marks of origins filed longer ago than a session can be resumed":
    let repo = freshTaskRepo("capture-tidy-marks")
    let filed = repo / ".git" / "nimject" / "filed"
    createDir(filed)
    for (name, text) in [
      ("old", "2026-11-13T13:02:11Z\n"),
      ("recent", "2026-11-15T13:02:11Z\n"),
      ("unreadable", "yesterday\n"),
    ]:
      writeFile(filed / name, text)
    check hookDone(repo, input("SessionStart", repo)).written.mapIt(it.path).sorted ==
      @[filed / "old", filed / "unreadable"]
    check fileExists(filed / "recent")

  test "refusals":
    let repo = freshTaskRepo("capture-refused")
    let noSession = toolInput(
      repo, "TaskCreate", %*{"subject": "A"}, %*{"task": {"id": "1"}}, session = ""
    )
    check hookFrom(repo, noSession).error == "hook input: no session_id"
    let oddSession = toolInput(
      repo, "TaskCreate", %*{"subject": "A"}, %*{"task": {"id": "1"}}, session = "../x"
    )
    check hookFrom(repo, oddSession).error ==
      "hook input: session_id '../x' is not a usable name"

  test "end to end: a todo is filed, worked on and done":
    let repo = freshTaskRepo("capture-e2e")
    check nimject("hook", repo, created(repo, "1", "A")).code == 0
    check readFile(taskFiles(repo)[0]).contains("origin: claude-code:toolu_1\n")
    check nimject("hook", repo, updated(repo, "1", %*{"status": "in_progress"})).code ==
      0
    check readFile(taskFiles(repo)[0]).contains("status: active\n")
    check nimject("hook", repo, updated(repo, "1", %*{"status": "completed"})).code == 0
    check taskFiles(repo).len == 0
