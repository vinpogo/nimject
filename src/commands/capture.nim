## The `PostToolUse` part of `nimject hook` (design-doc §8.4): keeps a task
## file in step with each todo of a running session, so that what the session
## leaves undone is filed however it ends.
##
## What nimject last wrote for a todo is kept in the git directory, outside
## the task directory: a task file that differs from it was changed by someone
## else, and is left alone from then on. `tidyUp` drops what is kept for
## files that are no longer nimject's, so it does not pile up.

import std/[algorithm, json, options, os, sequtils, sugar]
import results
import ../context
import ../effects
import ../gitutils
import ../history
import ../store
import ../sysio
import ../core/[ids, task, taskformat, transcript]
import ./harvest

type
  Record = object ## What nimject last wrote for a todo, and where.
    task: string ## The task file, from the repository root.
    written: string

  Change = enum
    chNone
    chRewrite
    chRemove

const RecordDir = "nimject" / "todos"

func usableName(text: string): bool =
  text.len > 0 and text.allIt(it in {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '_'})

func recordPath(gitDir: string, call: TodoCall): Result[string, string] =
  if not call.sessionId.usableName:
    return err("hook input: session_id '" & call.sessionId & "' is not a usable name")
  if not call.todoId.usableName:
    return err("hook input: todo id '" & call.todoId & "' is not a usable name")
  ok(gitDir / RecordDir / (call.sessionId & "." & call.todoId & ".json"))

proc nimjects(record: Record, repoRoot: string): bool =
  ## Whether the record's task file is as nimject last wrote it.
  let maybeRaw = readFileContents(repoRoot / record.task)
  maybeRaw.isOk and maybeRaw.get == record.written

proc readRecord(path: string): Result[Option[Record], string] =
  if not pathExists(path):
    return ok(none(Record))
  let raw = ?readFileContents(path).mapErr(e => path & ": " & e)
  let node = ?catch(parseJson(raw)).mapErr(e => path & ": " & e.msg)
  if node.kind != JObject or node{"task"}.getStr.len == 0 or node{"written"}.isNil or
      node{"written"}.kind != JString:
    return err(path & ": not a record of a todo's task file")
  ok(some(Record(task: node{"task"}.getStr, written: node{"written"}.getStr)))

proc remember(path, repoRoot: string, file: TaskFile): seq[Effect] =
  ## The effects that save `file` and keep what was written in the record at
  ## `path`.
  let written = renderTask(file.task)
  let record = %*{"task": relativePath(file.path, repoRoot), "written": written}
  result.add(writeTo(file.path, written))
  if not directoryAt(parentDir(path)):
    result.add(createDirectory(parentDir(path)))
  result.add(writeTo(path, $record & "\n"))

func statusOf(todoStatus: string): Option[Status] =
  case todoStatus
  of "pending":
    some(stOpen)
  of "in_progress":
    some(stActive)
  else:
    none(Status)

func changed(task: Task, call: TodoCall, now: string): (Change, Task) =
  ## What a `TaskUpdate` call does to the task filed for its todo.
  if call.maybeStatus in [some("completed"), some("deleted")]:
    return (chRemove, task)
  var next = task
  if call.maybeStatus.isSome and statusOf(call.maybeStatus.get).isSome:
    next.status = statusOf(call.maybeStatus.get).get
  if call.maybeSubject.isSome and titleOf(call.maybeSubject.get).len > 0:
    next.title = titleOf(call.maybeSubject.get)
  if call.maybeDescription.isSome:
    next.body = bodyOf(call.maybeDescription.get)
  if next == task:
    return (chNone, task)
  next.updated = now
  (chRewrite, next)

proc captureCreate(
    ctx: Context,
    repoRoot, taskDir, gitDir, record: string,
    call: TodoCall,
    effects: var Effects,
): Result[void, string] =
  let maybeDraft = draftOf(call.todo)
  if maybeDraft.isNone:
    effects.add(warn(call.todo.origin & ": a todo without a subject, not filed"))
    return ok()
  let open = (?entries(taskDir)).taskFiles
  if open.anyIt(it.task.origin == some(call.todo.origin)):
    return ok()
  let id = ?freshId(?idsInUse(repoRoot, taskDir), ctx.randomBytes)
  let file = newTaskFile(taskDir, newTask(maybeDraft.get, id, ctx.now))
  effects.add(remember(record, repoRoot, file))
  effects.add(markFiled(filedDirIn(gitDir), call.todo.origin, ctx.now))
  effects.add(warn(id & "  " & file.task.title))
  ok()

proc captureUpdate(
    ctx: Context, repoRoot, record: string, call: TodoCall, effects: var Effects
): Result[void, string] =
  let maybeRecord = ?readRecord(record)
  if maybeRecord.isNone:
    return ok()
  if not maybeRecord.get.nimjects(repoRoot):
    # Gone, or changed by someone else: no longer nimject's to change.
    effects.add(deleteAt(record))
    return ok()
  let path = repoRoot / maybeRecord.get.task
  let task =
    ?taskIn(extractFilename(path), maybeRecord.get.written).mapErr(e => path & ": " & e)
  let (change, next) = changed(task, call, ctx.now)
  case change
  of chNone:
    discard
  of chRewrite:
    effects.add(remember(record, repoRoot, TaskFile(path: path, task: next)))
  of chRemove:
    effects.add(deleteAt(path))
    effects.add(deleteAt(record))
    effects.add(warn(task.id & "  " & task.title & ": its todo is done or deleted"))
  ok()

proc captureTodo*(
    ctx: Context, repoRoot, taskDir: string, call: TodoCall, effects: var Effects
): Result[void, string] =
  ## Files the todo a `TaskCreate` call adds, or applies a `TaskUpdate` call to
  ## the task filed for its todo.
  let gitDir = ?gitDirOf(repoRoot)
  let record = ?recordPath(gitDir, call)
  case call.kind
  of tcCreate:
    captureCreate(ctx, repoRoot, taskDir, gitDir, record, call, effects)
  of tcUpdate:
    captureUpdate(ctx, repoRoot, record, call, effects)

proc tidyUp*(
    ctx: Context, repoRoot: string, effects: var Effects
): Result[void, string] =
  ## Drops the records of task files no longer nimject's, and the marks of
  ## origins filed longer ago than a session can be resumed.
  let gitDir = ?gitDirOf(repoRoot)
  var stale = ?staleMarks(filedDirIn(gitDir), ctx.now)
  let recordDir = gitDir / RecordDir
  if directoryAt(recordDir):
    for path in (?filesIn(recordDir)).sorted:
      let maybeRecord = readRecord(path)
      if maybeRecord.isErr or maybeRecord.get.isNone or
          not maybeRecord.get.get.nimjects(repoRoot):
        stale.add(path)
  for path in stale:
    effects.add(deleteAt(path))
  ok()
