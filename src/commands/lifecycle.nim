## `start`, `suspect`, `reopen`, `done` and `drop` (design-doc §6, §7): a
## task's status moves, or its file goes.

import std/options
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio
import ../core/[lifecycle, task, taskformat]

const IdArgument =
  ArgumentSpec(name: "id", help: "the task's id, or a unique prefix of it")

proc located(ctx: Context, reference: string): Result[TaskFile, string] =
  (?entries(?findTaskDir(ctx.workingDir))).resolve(reference)

proc moveTo(file: TaskFile, moved: Task, effects: var Effects) =
  ## Saves the moved task where it was read, and says how it moved.
  effects.add(save(TaskFile(path: file.path, task: moved)))
  effects.add(say(moved.id & ": " & $file.task.status & " → " & $moved.status))

proc cmdStart*(
    ctx: Context, reference: string, effects: var Effects
): Result[void, string] =
  let file = ?located(ctx, reference)
  moveTo(file, ?started(file.task, ctx.now), effects)
  ok()

proc cmdSuspect*(
    ctx: Context,
    reference: string,
    maybeCommit, maybeReason: Option[string],
    effects: var Effects,
): Result[void, string] =
  if maybeCommit.isNone or maybeReason.isNone:
    return err("`suspect` needs --commit <rev> and --reason <text>")
  let file = ?located(ctx, reference)
  let evidence = Evidence(
    commit: ?commitHash(?findRepoRoot(ctx.workingDir), maybeCommit.get),
    reason: ?checkedLine(maybeReason.get, "reason"),
  )
  moveTo(file, suspected(file.task, evidence, ctx.now), effects)
  ok()

proc cmdReopen*(
    ctx: Context, reference: string, effects: var Effects
): Result[void, string] =
  let file = ?located(ctx, reference)
  moveTo(file, ?reopened(file.task, ctx.now), effects)
  ok()

proc close(
    ctx: Context, reference, how: string, effects: var Effects
): Result[void, string] =
  ## Deletes the task's file: the commit that deletes it is the task's record.
  let file = ?located(ctx, reference)
  let shown = relativePath(file.path, ?findRepoRoot(ctx.workingDir))
  effects.add(remove(file))
  effects.add(
    say(
      file.task.id & ": " & how & ", deleted " & shown &
        "; commit the deletion with the work"
    )
  )
  ok()

proc cmdDone*(
    ctx: Context, reference: string, effects: var Effects
): Result[void, string] =
  close(ctx, reference, "done", effects)

proc cmdDrop*(
    ctx: Context, reference: string, effects: var Effects
): Result[void, string] =
  close(ctx, reference, "dropped", effects)

const
  StartCommand* = initCommand(
    name = "start",
    summary = "Mark a task as being worked on.",
    arguments = @[IdArgument],
    handler = proc(call: tuple[id: string], effects: var Effects): Result[int, string] =
      ?cmdStart(?systemContext(), call.id, effects)
      ok(0),
  )
  SuspectCommand* = initCommand(
    name = "suspect",
    summary = "Mark a task as maybe done, with a commit and a reason.",
    options = @[
      OptionSpec(
        long: "commit",
        short: 'c',
        hasValue: true,
        help: "the commit that may have done it (required)",
      ),
      OptionSpec(
        long: "reason",
        short: 'r',
        hasValue: true,
        help: "why it may be done, in one line (required)",
      ),
    ],
    arguments = @[IdArgument],
    handler = proc(
        call: tuple[id: string, commit, reason: Option[string]], effects: var Effects
    ): Result[int, string] =
      ?cmdSuspect(?systemContext(), call.id, call.commit, call.reason, effects)
      ok(0),
  )
  ReopenCommand* = initCommand(
    name = "reopen",
    summary = "Mark a task as open again, dropping its evidence.",
    arguments = @[IdArgument],
    handler = proc(call: tuple[id: string], effects: var Effects): Result[int, string] =
      ?cmdReopen(?systemContext(), call.id, effects)
      ok(0),
  )
  DoneCommand* = initCommand(
    name = "done",
    summary = "Close a task as done: delete its file.",
    arguments = @[IdArgument],
    handler = proc(call: tuple[id: string], effects: var Effects): Result[int, string] =
      ?cmdDone(?systemContext(), call.id, effects)
      ok(0),
  )
  DropCommand* = initCommand(
    name = "drop",
    summary = "Close a task without doing it: delete its file.",
    arguments = @[IdArgument],
    handler = proc(call: tuple[id: string], effects: var Effects): Result[int, string] =
      ?cmdDrop(?systemContext(), call.id, effects)
      ok(0),
  )
