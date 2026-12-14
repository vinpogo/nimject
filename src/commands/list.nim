## `nimject list` (design-doc §7): the open tasks, newest first.

import std/[algorithm, json, options, sequtils, strutils]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio
import ../core/task

const StatusWidth = len("suspected")

func statusesIn(maybeStatuses: Option[string]): Result[set[Status], string] =
  ## Every status when none is given; else those named, separated by commas.
  if maybeStatuses.isNone:
    return ok({Status.low .. Status.high})
  var statuses: set[Status]
  for name in maybeStatuses.get.split(','):
    statuses.incl(?parseStatus(name.strip))
  ok(statuses)

func newestFirst(a, b: TaskFile): int =
  result = cmp(b.task.created, a.task.created)
  if result == 0:
    result = cmp(a.task.id, b.task.id)

func line(task: Task): string =
  task.id & "  " & alignLeft($task.status, StatusWidth) & "  " & task.title

proc warnings*(entries: seq[Entry], repoRoot: string): Effects =
  ## A warning for each file named like a task that does not read as one,
  ## naming it relative to the repository root.
  for entry in entries:
    if entry.task.isErr:
      var problem = entry.task.error
      problem.removePrefix(entry.path)
      result.add(warn("skipped " & relativePath(entry.path, repoRoot) & problem))

proc cmdList*(
    ctx: Context, maybeStatuses: Option[string], json: bool, effects: var Effects
): Result[void, string] =
  let statuses = ?statusesIn(maybeStatuses)
  let taskDir = ?findTaskDir(ctx.workingDir)
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let found = ?entries(taskDir)
  let listed = found.taskFiles.filterIt(it.task.status in statuses).sorted(newestFirst)
  effects.add(warnings(found, repoRoot))
  if json:
    effects.add(say($(%listed.mapIt(it.toJson(repoRoot)))))
  elif listed.len == 0:
    effects.add(say("No tasks."))
  else:
    for file in listed:
      effects.add(say(line(file.task)))
  ok()

const ListCommand* = initCommand(
  name = "list",
  summary = "List the open tasks, newest first.",
  options = @[
    OptionSpec(
      long: "status",
      short: 's',
      hasValue: true,
      help: "only tasks with this status, or these, separated by commas",
    ),
    OptionSpec(long: "json", help: "print a JSON array of the tasks"),
  ],
  handler = proc(
      call: tuple[status: Option[string], json: bool], effects: var Effects
  ): Result[int, string] =
    ?cmdList(?systemContext(), call.status, call.json, effects)
    ok(0),
)
