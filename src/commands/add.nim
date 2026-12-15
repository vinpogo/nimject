## `nimject add` (design-doc §7): a new open task, from a title or from a
## whole task on stdin.

import std/sugar
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../history
import ../store
import ../core/[ids, task, taskformat]

const StdinTitle* = "-"

proc draftFrom(ctx: Context, title: string): Result[Draft, string] =
  if title == StdinTitle:
    return parseDraft(?ctx.readStdin()).mapErr(e => "stdin: " & e)
  ok(Draft(title: ?checkedLine(title, "title"), source: srcManual))

proc cmdAdd*(ctx: Context, title: string, effects: var Effects): Result[void, string] =
  let taskDir = ?findTaskDir(ctx.workingDir)
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let draft = ?draftFrom(ctx, title)
  let id = ?freshId(?idsInUse(repoRoot, taskDir), ctx.randomBytes)
  effects.add(save(newTaskFile(taskDir, newTask(draft, id, ctx.now))))
  effects.add(say(id))
  ok()

const AddCommand* = initCommand(
  name = "add",
  summary = "Create an open task and print its id.",
  arguments = @[
    ArgumentSpec(
      name: "title", help: "the task's title, or - to read a whole task from stdin"
    )
  ],
  handler = proc(
      call: tuple[title: string], effects: var Effects
  ): Result[int, string] =
    ?cmdAdd(?systemContext(), call.title, effects)
    ok(0),
)
