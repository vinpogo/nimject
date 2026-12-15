import std/[options, sequtils, strutils, unittest]
import core/[task, transcript]
import support

const Fixture = ProjectRoot & "/tests/fixtures/claude-code-tasks.jsonl"

proc assistant(blocks: string): string =
  """{"type": "assistant", "message": {"content": [""" & blocks & "]}}"

proc user(blocks: string, extra = ""): string =
  """{"type": "user", "message": {"content": [""" & blocks & "]}" & extra & "}"

proc create(id, subject: string, description = ""): string =
  assistant(
    """{"type": "tool_use", "id": """" & id &
      """", "name": "TaskCreate", "input": {"subject": """" & subject &
      """", "description": """" & description & """"}}"""
  )

proc update(id, input: string): string =
  assistant(
    """{"type": "tool_use", "id": """" & id & """", "name": "TaskUpdate", "input": """ &
      input & "}"
  )

proc answer(id, text: string, failed = false): string =
  user(
    """{"type": "tool_result", "tool_use_id": """" & id & """", "content": """" & text &
      """", "is_error": """ & $failed & "}"
  )

proc created(id, todoId: string): string =
  answer(id, "Task #" & todoId & " created successfully: whatever")

suite "the latest todo list":
  test "the fixture leaves two unfinished todos, as its README says":
    let todos = unfinishedTodos(readFile(Fixture))
    check todos.mapIt(it.origin) ==
      @["claude-code:toolu_fixture_create_2", "claude-code:toolu_fixture_create_5"]
    check todos[0] ==
      Todo(
        callId: "toolu_fixture_create_2",
        subject: "Write a test for retries",
        status: tdPending,
      )
    check todos[1] ==
      Todo(
        callId: "toolu_fixture_create_5",
        subject: "Benchmark the retry loop under load",
        description: "Compare with and without backoff.",
        status: tdInProgress,
      )

  test "completed todos stay on the list, deleted ones leave it":
    let todos = latestTodos(readFile(Fixture))
    check todos.mapIt(it.callId) ==
      @["toolu_fixture_create_1", "toolu_fixture_create_2", "toolu_fixture_create_5"]
    check todos[0].status == tdCompleted

  test "a call without a result did not take effect":
    let transcript = [
      create("c1", "A"),
      created("c1", "1"),
      update("u1", """{"taskId": "1", "status": "completed"}"""),
    ].join("\n")
    check latestTodos(transcript).mapIt(it.status) == @[tdPending]
    check latestTodos([create("c1", "A")].join("\n")).len == 0

  test "a result may be a list of text blocks, and a todo id a number":
    let transcript = [
      create("c1", "A"),
      user(
        """{"type": "tool_result", "tool_use_id": "c1", "content": [{"type": "text", "text": "Task #7 created successfully: A"}]}"""
      ),
      update("u1", """{"taskId": 7, "status": "in_progress", "description": "now"}"""),
      answer("u1", "Updated task #7"),
    ].join("\n")
    check latestTodos(transcript) ==
      @[Todo(callId: "c1", subject: "A", description: "now", status: tdInProgress)]

  test "the todo id from toolUseResult wins over the text":
    let transcript = [
      create("c1", "A"),
      user(
        """{"type": "tool_result", "tool_use_id": "c1", "content": "Task #1 created successfully: A"}""",
        """, "toolUseResult": {"task": {"id": "9"}}""",
      ),
      update("u1", """{"taskId": "9", "status": "completed"}"""),
      answer("u1", "Updated task #9"),
    ].join("\n")
    check unfinishedTodos(transcript).len == 0

  test "updates to an unknown todo, and unknown statuses, change nothing":
    let transcript = [
      create("c1", "A"),
      created("c1", "1"),
      update("u1", """{"taskId": "2", "status": "completed"}"""),
      answer("u1", "ok"),
      update("u2", """{"taskId": "1", "status": "blocked"}"""),
      answer("u2", "ok"),
    ].join("\n")
    check latestTodos(transcript).mapIt(it.status) == @[tdPending]

  test "a call recorded again counts once, where it first appeared":
    let transcript = [
      create("c1", "A"),
      created("c1", "1"),
      update("u1", """{"taskId": "1", "status": "completed"}"""),
      answer("u1", "ok"),
      create("c1", "A"),
      created("c1", "1"),
    ].join("\n")
    check unfinishedTodos(transcript).len == 0

  test "lines that are not JSON objects are skipped":
    let transcript = [
      "", "not json", "[1, 2]", create("c1", "A"), created("c1", "1"), "{\"type\":"
    ].join("\n")
    check latestTodos(transcript).len == 1

suite "the task a todo becomes":
  test "the subject on one line, the description as the body":
    let draft = draftOf(
      Todo(
        callId: "c1",
        subject: "  Two\n  lines ",
        description: "\n\nBody\n  indented\n\n",
      )
    ).get
    check draft ==
      Draft(
        title: "Two lines",
        source: srcHarvest,
        origin: some("claude-code:c1"),
        body: "Body\n  indented\n",
      )

  test "no description, no body":
    check draftOf(Todo(callId: "c1", subject: "A")).get.body == ""

  test "no subject, no task":
    check draftOf(Todo(callId: "c1", subject: " \n ")).isNone
