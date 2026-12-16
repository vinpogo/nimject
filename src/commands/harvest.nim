## `nimject harvest` (design-doc §8): file a session's unfinished todos as
## tasks, each once.
##
## Every origin nimject files is marked in the git directory, so that a todo
## whose task was closed and not committed yet is not filed again.

import std/[options, os, sequtils, strutils, sugar]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../history
import ../store
import ../sysio
import ../core/[ids, task, transcript]

const FiledDir = "nimject" / "filed"

func filedDirIn*(gitDir: string): string =
  ## Where the origins nimject filed are marked.
  gitDir / FiledDir

func markerOf(filedDir, origin: string): string =
  ## A file name per origin, every character not safe in one escaped.
  var name: string
  for character in origin:
    if character in {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '_'}:
      name.add(character)
    else:
      name.add('%' & toHex(ord(character), 2))
  filedDir / name

proc markFiled*(filedDir, origin: string): seq[Effect] =
  ## The effects that mark `origin` as filed.
  if not directoryAt(filedDir):
    result.add(createDirectory(filedDir))
  result.add(writeTo(markerOf(filedDir, origin), ""))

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
    origin in open or pathExists(markerOf(filedDir, origin)) or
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
    effects.add(writeTo(markerOf(filedDir, file.task.origin.get), ""))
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
