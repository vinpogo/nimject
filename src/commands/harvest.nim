## `nimject harvest` (design-doc §8): file a session's unfinished todos as
## tasks, each once.
##
## Every origin nimject files is marked in the git directory, so that a todo
## whose task was closed and not committed yet is not filed again.

import std/[algorithm, options, os, sequtils, strutils, sugar, times]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../history
import ../store
import ../sysio
import ../core/[ids, task, transcript]

const
  FiledDir = "nimject" / "filed"
  MarkedFor = initDuration(days = 30)
    ## How long Claude Code keeps a session's transcript by default
    ## (`cleanupPeriodDays`): until then the session can be resumed, and its
    ## todos come back with it.

func filedDirIn*(gitDir: string): string =
  ## Where the origins nimject filed are marked, each with the time it was.
  gitDir / FiledDir

func markOf(filedDir, origin: string): string =
  ## A file name per origin, every character not safe in one escaped.
  var name: string
  for character in origin:
    if character in {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '_'}:
      name.add(character)
    else:
      name.add('%' & toHex(ord(character), 2))
  filedDir / name

func mark(filedDir, origin, now: string): Effect =
  writeTo(markOf(filedDir, origin), now & "\n")

proc markFiled*(filedDir, origin, now: string): seq[Effect] =
  ## The effects that mark `origin` as filed at `now`.
  if not directoryAt(filedDir):
    result.add(createDirectory(filedDir))
  result.add(mark(filedDir, origin, now))

proc staleMarks*(filedDir, now: string): Result[seq[string], string] =
  ## The marks older than a session can be resumed, and those that say no time.
  if not directoryAt(filedDir):
    return ok(newSeq[string]())
  let cutoff = ?timeOf(now) - MarkedFor
  var stale: seq[string]
  for path in (?filesIn(filedDir)).sorted:
    let marked = timeOf((?readFileContents(path)).strip)
    if marked.isErr or marked.get < cutoff:
      stale.add(path)
  ok(stale)

proc openOrigins(taskDir: string): Result[seq[string], string] =
  ## The origins of the open tasks.
  ok(
    (?entries(taskDir)).taskFiles.filterIt(it.task.origin.isSome).mapIt(
      it.task.origin.get
    )
  )

proc everFiled(
    repoRoot, taskDir, filedDir: string, open: seq[string], origin: string
): Result[bool, string] =
  ok(
    origin in open or pathExists(markOf(filedDir, origin)) or
      ?everCommitted(repoRoot, taskDir, origin)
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
  let open = ?openOrigins(taskDir)
  let filedDir = filedDirIn(?gitDirOf(repoRoot))
  var taken = ?idsInUse(repoRoot, taskDir)
  var filed: seq[TaskFile]
  for todo in todos:
    if ?everFiled(repoRoot, taskDir, filedDir, open, todo.origin):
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
  if filed.len > 0 and not directoryAt(filedDir):
    effects.add(createDirectory(filedDir))
  for file in filed:
    effects.add(save(file))
    effects.add(mark(filedDir, file.task.origin.get, ctx.now))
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
