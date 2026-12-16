## `nimject hook` (design-doc §10): what the Claude Code plugin's hooks run.
## Reads the hook's input from stdin and works from the hook's `cwd`, which
## follows the agent into a worktree, unlike the hook's own working directory.

import std/[json, options, os, sequtils, strutils, sugar]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio
import ../core/task
import ../core/transcript
import ./capture
import ./harvest

type HookInput = object
  event: string
  cwd: string
  transcript: Option[string]
  node: JsonNode ## The whole input.

const
  StartEvent = "SessionStart"
  HarvestEvents = ["SessionEnd", "PreCompact"]
  ToolEvent = "PostToolUse"
  TodoToolsVariable = "CLAUDE_CODE_ENABLE_TODO_TOOLS"
  WithoutTodoTools =
    "If you have no TaskCreate or TodoWrite tool, no todo list is filed for you " &
    "when the session ends: file work you leave undone with `nimject add` " &
    "before ending your turn."

func text(input: JsonNode, key: string): Option[string] =
  let node = input{key}
  if node.isNil or node.kind != JString or node.getStr.len == 0:
    return none(string)
  some(node.getStr)

proc parseHookInput(raw: string): Result[HookInput, string] =
  let input = ?catch(parseJson(raw)).mapErr(e => "not JSON: " & e.msg)
  if input.kind != JObject:
    return err("not a JSON object")
  let maybeEvent = input.text("hook_event_name")
  let maybeCwd = input.text("cwd")
  if maybeEvent.isNone:
    return err("no hook_event_name")
  if maybeCwd.isNone:
    return err("no cwd")
  ok(
    HookInput(
      event: maybeEvent.get,
      cwd: maybeCwd.get,
      transcript: input.text("transcript_path"),
      node: input,
    )
  )

func plural(count: int, noun: string): string =
  $count & " " & noun & (if count == 1: "" else: "s")

func summary(found: seq[Entry], shownDir: string): string =
  ## One line for the agent: how many tasks there are, by status.
  let tasks = found.taskFiles
  if tasks.len == 0:
    result = "nimject: no tasks in " & shownDir & "."
  else:
    var counts: seq[string]
    for status in Status:
      let count = tasks.countIt(it.task.status == status)
      if count > 0:
        counts.add($count & " " & $status)
    result =
      "nimject: " & plural(tasks.len, "task") & " in " & shownDir & ": " &
      counts.join(", ") & ". `nimject list` lists them."
  let unread = found.problems.len
  if unread > 0:
    result.add(
      " " & plural(unread, "file") & " there " & (if unread == 1: "does" else: "do") &
        " not read as a task; `nimject lint` says why."
    )

func turnedOn(value: string): bool =
  value.toLowerAscii in ["1", "true", "yes", "on"]

proc cmdHook*(ctx: Context, effects: var Effects): Result[void, string] =
  let input = ?parseHookInput(?ctx.readStdin()).mapErr(e => "hook input: " & e)
  if input.event notin [StartEvent, ToolEvent] and input.event notin HarvestEvents:
    return err("hook: nothing to do on " & input.event)
  var maybeCall = none(TodoCall)
  if input.event == ToolEvent:
    maybeCall = ?todoCallOf(input.node).mapErr(e => "hook input: " & e)
    if maybeCall.isNone:
      return ok()
  let maybeRoot = ?repoRootOf(input.cwd)
  if maybeRoot.isNone:
    return ok()
  let maybeTaskDir = nearestTaskDir(?realPath(input.cwd), maybeRoot.get)
  if maybeTaskDir.isNone:
    return ok()
  let taskDir = maybeTaskDir.get
  if input.event == StartEvent:
    let shownDir = relativePath(taskDir, maybeRoot.get)
    var line = summary(?entries(taskDir), shownDir)
    # Only the agent knows whether it has todo tools; the variable is the one
    # sign of them the hook gets.
    if not ctx.environment(TodoToolsVariable).turnedOn:
      line.add(" " & WithoutTodoTools)
    var tidied: Effects
    let tidy = tidyUp(ctx, maybeRoot.get, tidied)
    effects.add(say(line))
    # Tidying up is not worth losing the line for.
    effects.add(
      if tidy.isOk:
        tidied
      else:
        @[warn("nimject: " & tidy.error)]
    )
    return ok()
  if maybeCall.isSome:
    return captureTodo(ctx, maybeRoot.get, taskDir, maybeCall.get, effects)
  if input.transcript.isNone:
    return err("hook input: no transcript_path")
  var hookCtx = ctx
  hookCtx.workingDir = input.cwd
  var harvested: Effects
  ?cmdHarvest(hookCtx, input.transcript, harvested)
  for effect in harvested:
    # Stdout of a PreCompact hook becomes instructions for the summary.
    effects.add(
      if effect.kind == ekSay:
        warn(effect.text)
      else:
        effect
    )
  ok()

const HookCommand* = initCommand(
  name = "hook",
  summary =
    "Run from a Claude Code hook: report open tasks, file todos, or harvest the session.",
  handler = proc(call: tuple[], effects: var Effects): Result[int, string] =
    ?cmdHook(?systemContext(), effects)
    ok(0),
)
