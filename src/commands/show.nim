## `nimject show` (design-doc §7): one task, by its id or a prefix of it, open
## or closed.

import std/[json, options, sequtils, strutils]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../history
import ../store
import ../sysio
import ../core/ids

proc closedJson(closed: ClosedTask): JsonNode =
  %*{
    "commit": closed.closing.hash,
    "date": closed.closingTime,
    "subject": closed.closing.subject,
  }

proc fileText(raw: string): string =
  ## A file as one `say`: its last newline is the one `say` adds back.
  result = raw
  result.removeSuffix('\n')

proc showOpen(
    file: TaskFile, repoRoot: string, json: bool, effects: var Effects
): Result[void, string] =
  if json:
    var shown = file.toJson(repoRoot)
    shown["closed"] = newJNull()
    effects.add(say($shown))
  else:
    effects.add(say(fileText(?readFileContents(file.path))))
  ok()

proc showClosed(
    closed: ClosedTask, repoRoot: string, json: bool, effects: var Effects
) =
  if json:
    var shown = closed.file.toJson(repoRoot)
    shown["closed"] = closedJson(closed)
    effects.add(say($shown))
  else:
    effects.add(say(fileText(closed.raw)))
    effects.add(
      warn(
        closed.file.task.id & ": closed in " & closed.closing.shortHash & " on " &
          closed.closingTime & ": " & closed.closing.subject
      )
    )

proc cmdShow*(
    ctx: Context, reference: string, json: bool, effects: var Effects
): Result[void, string] =
  ## An open task when any open task's id starts with `reference`; a closed
  ## one from git history only when none does.
  let taskDir = ?findTaskDir(ctx.workingDir)
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let found = ?entries(taskDir)
  if reference.len < MinPrefixLength or found.anyIt(it.id.startsWith(reference)):
    return showOpen(?found.resolve(reference), repoRoot, json, effects)
  let maybeClosed = ?resolveClosed(repoRoot, taskDir, reference)
  if maybeClosed.isNone:
    return err("no task with an id starting '" & reference & "', open or closed")
  showClosed(maybeClosed.get, repoRoot, json, effects)
  ok()

const ShowCommand* = initCommand(
  name = "show",
  summary = "Print a task, open or closed: its file as it is, or as it was.",
  options = @[OptionSpec(long: "json", help: "print the task as a JSON object")],
  arguments =
    @[ArgumentSpec(name: "id", help: "the task's id, or at least 2 characters of it")],
  handler = proc(
      call: tuple[id: string, json: bool], effects: var Effects
  ): Result[int, string] =
    ?cmdShow(?systemContext(), call.id, call.json, effects)
    ok(0),
)
