## `nimject harvest` (design-doc §8): file a session's unfinished todos as
## tasks, each once.

import std/[options, os, sequtils, sugar]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../history
import ../store
import ../sysio
import ../core/[ids, task, transcript]

proc filedOrigins(taskDir: string): Result[seq[string], string] =
  ## The origins of the open tasks.
  ok(
    (?entries(taskDir)).taskFiles.filterIt(it.task.origin.isSome).mapIt(
      it.task.origin.get
    )
  )

proc cmdHarvest*(
    ctx: Context, maybeTranscript: Option[string], effects: var Effects
): Result[void, string] =
  if maybeTranscript.isNone:
    return err("harvest needs --transcript <path>")
  let taskDir = ?findTaskDir(ctx.workingDir)
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let path = absolutePath(maybeTranscript.get, ctx.workingDir)
  let todos = unfinishedTodos(?readFileContents(path).mapErr(e => path & ": " & e))
  let open = ?filedOrigins(taskDir)
  var taken = ?idsInUse(repoRoot, taskDir)
  var filed: seq[TaskFile]
  for todo in todos:
    if todo.origin in open or ?everCommitted(repoRoot, taskDir, todo.origin):
      continue
    let maybeDraft = draftOf(todo)
    if maybeDraft.isNone:
      effects.add(warn(todo.origin & ": a todo without a subject, not filed"))
      continue
    let id = ?freshId(taken, ctx.randomBytes)
    taken.add(id)
    filed.add(newTaskFile(taskDir, newTask(maybeDraft.get, id, ctx.now)))
  if filed.len == 0:
    effects.add(warn("nothing to harvest: every unfinished todo is filed already"))
  for file in filed:
    effects.add(save(file))
    effects.add(say(file.task.id & "  " & file.task.title))
  ok()

const HarvestCommand* = initCommand(
  name = "harvest",
  summary = "File a Claude Code session's unfinished todos as open tasks.",
  options = @[
    OptionSpec(
      long: "transcript",
      short: 't',
      hasValue: true,
      help: "the session's transcript, a JSONL file (required)",
    )
  ],
  handler = proc(
      call: tuple[transcript: Option[string]], effects: var Effects
  ): Result[int, string] =
    ?cmdHarvest(?systemContext(), call.transcript, effects)
    ok(0),
)
