## The task directory (design-doc §4) and the task files in it: where it is,
## what it holds, and the effects that change it. Reads; never writes itself.

import std/[algorithm, json, options, sequtils, strutils, sugar]
import results
import ./sysio
import ./gitutils
import ./effects
import ./core/[ids, task, taskformat, taskjson]

const
  TaskDirName* = ".tasks"
  KeepFileName* = ".gitkeep" ## Keeps an empty task directory in git.

type
  TaskFile* = object
    ## A task and the file it lives in. The file keeps its name for good: a
    ## task saved again is written where it was read.
    path*: string
    task*: Task

  Entry* = object ## A file of the task directory named like a task, read or not.
    id*: string
    path*: string
    task*: Result[Task, string]

proc nearestTaskDir*(start, repoRoot: string): Option[string] =
  ## The nearest task directory from `start` up to `repoRoot`, both included.
  ## Both are real paths.
  var dir = start
  while true:
    if directoryAt(dir / TaskDirName):
      return some(dir / TaskDirName)
    if dir == repoRoot or parentDir(dir) == dir:
      return none(string)
    dir = parentDir(dir)

proc findTaskDir*(start: string): Result[string, string] =
  ## The task directory the commands run from `start` work on.
  let here = ?realPath(start)
  let maybeTaskDir = nearestTaskDir(here, ?findRepoRoot(here))
  if maybeTaskDir.isNone:
    return err("no task directory here or above; run `nimject init` to create one")
  ok(maybeTaskDir.get)

proc taskDirOf*(start: string): Result[Option[string], string] =
  ## The task directory the commands run from `start` would work on; none
  ## when `start` is not a directory in a git repository, or has no task
  ## directory here or above.
  let maybeRoot = ?repoRootOf(start)
  if maybeRoot.isNone:
    return ok(none(string))
  ok(nearestTaskDir(?realPath(start), maybeRoot.get))

proc visibleFiles(taskDir: string): Result[seq[string], string] =
  ## The regular files of the task directory, dotfiles left out, by name.
  ok((?filesIn(taskDir)).filterIt(not extractFilename(it).startsWith(".")).sorted)

proc taskIn*(name, raw: string): Result[Task, string] =
  ## The task a file named `name` holding `raw` is, whose name must carry its
  ## id. Errors do not name the file.
  let maybeId = idOfFileName(name)
  if maybeId.isNone:
    return err("not named like a task, <id>-<slug>.md")
  let task = ?parseTask(raw)
  if task.id != maybeId.get:
    return err("id: '" & task.id & "' does not match the file name")
  ok(task)

proc readTaskFile*(path: string): Result[Task, string] =
  ## The task in the file at `path`, whose name must carry its id. Errors name
  ## the file.
  let name = extractFilename(path)
  if idOfFileName(name).isNone:
    return err(path & ": not named like a task, <id>-<slug>.md")
  let raw = ?readFileContents(path).mapErr(e => path & ": " & e)
  taskIn(name, raw).mapErr(e => path & ": " & e)

proc takenIds*(taskDir: string): Result[seq[string], string] =
  ## Every id a file of the task directory starts with (§5.1).
  var ids: seq[string]
  for path in ?filesIn(taskDir):
    let maybeId = idTakenBy(extractFilename(path))
    if maybeId.isSome:
      ids.add(maybeId.get)
  ok(ids)

proc entries*(taskDir: string): Result[seq[Entry], string] =
  ## The files named like a task, each read, by name. Files named otherwise are
  ## left out: only `lint` looks at them.
  var found: seq[Entry]
  for path in ?visibleFiles(taskDir):
    let maybeId = idOfFileName(extractFilename(path))
    if maybeId.isSome:
      found.add(Entry(id: maybeId.get, path: path, task: readTaskFile(path)))
  ok(found)

func taskFiles*(entries: seq[Entry]): seq[TaskFile] =
  ## The entries that read as a task.
  for entry in entries:
    if entry.task.isOk:
      result.add(TaskFile(path: entry.path, task: entry.task.get))

func problems*(entries: seq[Entry]): seq[string] =
  ## Why each entry that does not read as a task does not.
  for entry in entries:
    if entry.task.isErr:
      result.add(entry.task.error)

func resolve*(entries: seq[Entry], reference: string): Result[TaskFile, string] =
  ## The one task whose id is `reference` or starts with it (§5.1).
  if reference.len < MinPrefixLength:
    return err(
      "'" & reference & "': give an id, or at least " & $MinPrefixLength &
        " characters of one"
    )
  let matching = entries.filterIt(it.id.startsWith(reference))
  if matching.len == 0:
    return err("no task with an id starting '" & reference & "'")
  if matching.len > 1:
    return err(
      "'" & reference & "' is ambiguous: " &
        matching.mapIt(extractFilename(it.path)).join(", ")
    )
  let entry = matching[0]
  ok(TaskFile(path: entry.path, task: ?entry.task))

func newTaskFile*(taskDir: string, task: Task): TaskFile =
  ## Where a new task goes.
  TaskFile(path: taskDir / taskFileName(task.id, task.title), task: task)

func save*(file: TaskFile): Effect =
  writeTo(file.path, renderTask(file.task))

func remove*(file: TaskFile): Effect =
  deleteAt(file.path)

proc toJson*(file: TaskFile, repoRoot: string): JsonNode =
  ## The task in JSON (§7) with `path`, its file relative to the repository
  ## root.
  result = file.task.toJson
  result["path"] = %relativePath(file.path, repoRoot)
