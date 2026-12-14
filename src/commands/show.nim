## `nimject show` (design-doc §7): one task, by its id or a prefix of it.

import std/[json, strutils]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio

proc openTask(taskDir, reference: string): Result[TaskFile, string] =
  ## The task in the task directory. Closed tasks, whose files are gone, are
  ## found in git history instead (task e44hf).
  resolve(?entries(taskDir), reference)

proc cmdShow*(
    ctx: Context, reference: string, json: bool, effects: var Effects
): Result[void, string] =
  let taskDir = ?findTaskDir(ctx.workingDir)
  let file = ?openTask(taskDir, reference)
  if json:
    effects.add(say($file.toJson(?findRepoRoot(ctx.workingDir))))
  else:
    var raw = ?readFileContents(file.path)
    raw.removeSuffix('\n')
    effects.add(say(raw))
  ok()

const ShowCommand* = initCommand(
  name = "show",
  summary = "Print a task: its file as it is.",
  options = @[OptionSpec(long: "json", help: "print the task as a JSON object")],
  arguments =
    @[ArgumentSpec(name: "id", help: "the task's id, or at least 2 characters of it")],
  handler = proc(
      call: tuple[id: string, json: bool], effects: var Effects
  ): Result[int, string] =
    ?cmdShow(?systemContext(), call.id, call.json, effects)
    ok(0),
)
