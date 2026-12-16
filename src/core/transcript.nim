## Claude Code's todo tools: the todo list a session transcript leaves
## (design-doc §8.1), and the one call a `PostToolUse` hook is handed (§8.4).
## Pure: reads text and JSON, no I/O.

import std/[json, options, sets, strutils, tables]
import results
import ./task

type
  TodoStatus* = enum
    tdPending = "pending"
    tdInProgress = "in_progress"
    tdCompleted = "completed"

  Todo* = object
    callId*: string ## The `tool_use` id of the `TaskCreate` call that added it.
    subject*: string
    description*: string
    status*: TodoStatus

  Call = object
    id, name: string
    input: JsonNode

  TodoCallKind* = enum
    tcCreate
    tcUpdate

  TodoCall* = object ## A todo tool call that took effect, as a hook sees it.
    sessionId*: string
    todoId*: string ## Counts within the session.
    case kind*: TodoCallKind
    of tcCreate:
      todo*: Todo
    of tcUpdate:
      maybeStatus*: Option[string]
      maybeSubject*: Option[string]
      maybeDescription*: Option[string]

  Outcome = object
    failed: bool
    text: string
    maybeTodoId: Option[string] ## From `toolUseResult`, for a `TaskCreate`.

const
  CreateTool = "TaskCreate"
  UpdateTool = "TaskUpdate"
  OriginPrefix* = "claude-code:"

func origin*(todo: Todo): string =
  ## The `origin` a task filed for the todo has (§8.2).
  OriginPrefix & todo.callId

proc recordsIn(transcript: string): seq[JsonNode] =
  ## Every line that is a JSON object; the rest is skipped.
  for line in transcript.splitLines:
    let parsed = catch(parseJson(line))
    if parsed.isOk and parsed.get.kind == JObject:
      result.add(parsed.get)

func blocksOf(record: JsonNode): seq[JsonNode] =
  let content = record{"message", "content"}
  if content.isNil or content.kind != JArray:
    return
  for item in content:
    if item.kind == JObject:
      result.add(item)

func idText(node: JsonNode): Option[string] =
  ## A todo id, which a transcript may spell as text or as a number.
  if node.isNil:
    return none(string)
  case node.kind
  of JString:
    if node.getStr.len > 0:
      some(node.getStr)
    else:
      none(string)
  of JInt:
    some($node.getInt)
  else:
    none(string)

func textOf(content: JsonNode): string =
  ## A result's content: text, or a list of blocks of which the text ones
  ## count.
  if content.isNil:
    return ""
  case content.kind
  of JString:
    content.getStr
  of JArray:
    var parts: seq[string]
    for item in content:
      if item{"type"}.getStr == "text":
        parts.add(item{"text"}.getStr)
    parts.join("\n")
  else:
    ""

func createdIdIn(text: string): Option[string] =
  ## The id in `Task #<id> created successfully: …`.
  const Opening = "Task #"
  const Closing = " created successfully"
  if not text.startsWith(Opening):
    return none(string)
  let rest = text[Opening.len ..^ 1]
  let ending = rest.find(Closing)
  if ending <= 0:
    return none(string)
  some(rest[0 ..< ending])

proc callsAndOutcomes(
    transcript: string
): tuple[calls: seq[Call], outcomes: Table[string, Outcome]] =
  ## The task tool calls in transcript order, each once, and the results that
  ## answer them, by call id.
  var seen: HashSet[string]
  for record in recordsIn(transcript):
    let blocks = blocksOf(record)
    case record{"type"}.getStr
    of "assistant":
      for item in blocks:
        let id = item{"id"}.getStr
        let name = item{"name"}.getStr
        if item{"type"}.getStr == "tool_use" and name in [CreateTool, UpdateTool] and
            id.len > 0 and id notin seen:
          seen.incl(id)
          result.calls.add(Call(id: id, name: name, input: item{"input"}))
    of "user":
      var answers: seq[JsonNode]
      for item in blocks:
        if item{"type"}.getStr == "tool_result" and item{"tool_use_id"}.getStr.len > 0:
          answers.add(item)
      for answer in answers:
        var outcome =
          Outcome(failed: answer{"is_error"}.getBool, text: textOf(answer{"content"}))
        if answers.len == 1:
          outcome.maybeTodoId = idText(record{"toolUseResult", "task", "id"})
        let callId = answer{"tool_use_id"}.getStr
        if callId notin result.outcomes:
          result.outcomes[callId] = outcome
        elif result.outcomes[callId].maybeTodoId.isNone:
          result.outcomes[callId].maybeTodoId = outcome.maybeTodoId
    else:
      discard

func textField(input: JsonNode, key: string): Option[string] =
  let node = input{key}
  if node.isNil or node.kind != JString:
    none(string)
  else:
    some(node.getStr)

func todoStatus(text: string): Option[TodoStatus] =
  for status in TodoStatus:
    if $status == text:
      return some(status)
  none(TodoStatus)

func knownStatus(maybeStatus: Option[string]): bool =
  ## Whether a `TaskUpdate` may take effect: one with a status other than a
  ## todo's or `deleted` changes nothing (§8.1).
  maybeStatus.isNone or maybeStatus.get == "deleted" or
    todoStatus(maybeStatus.get).isSome

proc latestTodos*(transcript: string): seq[Todo] =
  ## The todo list replaying every call that took effect leaves, in the order
  ## the todos were created.
  let (calls, outcomes) = callsAndOutcomes(transcript)
  var todos: OrderedTable[string, Todo]
  for call in calls:
    if call.id notin outcomes or outcomes[call.id].failed:
      continue
    let outcome = outcomes[call.id]
    if call.name == CreateTool:
      var maybeTodoId = outcome.maybeTodoId
      if maybeTodoId.isNone:
        maybeTodoId = createdIdIn(outcome.text)
      if maybeTodoId.isSome:
        todos[maybeTodoId.get] = Todo(
          callId: call.id,
          subject: textField(call.input, "subject").get(""),
          description: textField(call.input, "description").get(""),
          status: tdPending,
        )
    else:
      let maybeTodoId = idText(call.input{"taskId"})
      if maybeTodoId.isNone or maybeTodoId.get notin todos:
        continue
      let todoId = maybeTodoId.get
      let maybeStatus = textField(call.input, "status")
      if not knownStatus(maybeStatus):
        continue
      if maybeStatus == some("deleted"):
        todos.del(todoId)
        continue
      if maybeStatus.isSome:
        todos[todoId].status = todoStatus(maybeStatus.get).get
      let maybeSubject = textField(call.input, "subject")
      if maybeSubject.isSome:
        todos[todoId].subject = maybeSubject.get
      let maybeDescription = textField(call.input, "description")
      if maybeDescription.isSome:
        todos[todoId].description = maybeDescription.get
  for todo in todos.values:
    result.add(todo)

func todoCallOf*(input: JsonNode): Result[Option[TodoCall], string] =
  ## The todo tool call a `PostToolUse` hook's input reports; none for another
  ## tool, or a call that did not take effect.
  let tool = input{"tool_name"}.getStr
  if tool notin [CreateTool, UpdateTool]:
    return ok(none(TodoCall))
  let sessionId = input{"session_id"}.getStr
  if sessionId.len == 0:
    return err("no session_id")
  let toolInput = input{"tool_input"}
  let response = input{"tool_response"}
  if toolInput.isNil or toolInput.kind != JObject or response.isNil or
      response.kind != JObject:
    return ok(none(TodoCall))
  if tool == CreateTool:
    let callId = input{"tool_use_id"}.getStr
    if callId.len == 0:
      return err("no tool_use_id")
    let maybeTodoId = idText(response{"task", "id"})
    if maybeTodoId.isNone:
      return ok(none(TodoCall))
    return ok(
      some(
        TodoCall(
          kind: tcCreate,
          sessionId: sessionId,
          todoId: maybeTodoId.get,
          todo: Todo(
            callId: callId,
            subject: textField(toolInput, "subject").get(""),
            description: textField(toolInput, "description").get(""),
            status: tdPending,
          ),
        )
      )
    )
  let maybeTodoId = idText(toolInput{"taskId"})
  let maybeStatus = textField(toolInput, "status")
  if maybeTodoId.isNone or not response{"success"}.getBool or
      not knownStatus(maybeStatus):
    return ok(none(TodoCall))
  ok(
    some(
      TodoCall(
        kind: tcUpdate,
        sessionId: sessionId,
        todoId: maybeTodoId.get,
        maybeStatus: maybeStatus,
        maybeSubject: textField(toolInput, "subject"),
        maybeDescription: textField(toolInput, "description"),
      )
    )
  )

proc unfinishedTodos*(transcript: string): seq[Todo] =
  ## The latest list's todos that are pending or in progress.
  for todo in latestTodos(transcript):
    if todo.status != tdCompleted:
      result.add(todo)

func titleOf*(subject: string): string =
  ## A todo's subject as a task title: on one line.
  subject.splitWhitespace.join(" ")

func bodyOf*(description: string): string =
  ## A todo's description as a task body: from its first line that is not
  ## blank, indentation kept, without trailing whitespace.
  let firstVisible = description.find(AllChars - Whitespace)
  if firstVisible < 0:
    return ""
  let lineStart = description.rfind(Newlines, last = firstVisible) + 1
  description[lineStart ..^ 1].strip(leading = false) & "\n"

func draftOf*(todo: Todo): Option[Draft] =
  ## The task harvest files for a todo: its subject on one line as the title,
  ## its description as the body. None for a todo without a subject.
  let title = titleOf(todo.subject)
  if title.len == 0:
    return none(Draft)
  some(
    Draft(
      title: title,
      source: srcHarvest,
      origin: some(todo.origin),
      body: bodyOf(todo.description),
    )
  )
