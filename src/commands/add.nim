## `nimject add` (design-doc §7): a new open task, from a title or from a
## whole task on stdin.

import std/[os, sequtils, strutils, sugar, times]
import results
import ../effects
import ../sysio
import ../task

const
  StdinTitle* = "-"
  IdAttempts = 100

type RandomBytes* = proc(count: int): Result[seq[byte], string]

proc takenIds*(taskDir: string): Result[seq[string], string] =
  ## Every id a file in the task directory starts with, named like a task or
  ## not, so a new task never shares one with a file that is only misnamed.
  var ids: seq[string]
  for path in ?filesIn(taskDir):
    let name = extractFilename(path)
    if name.len >= IdLength and isValidId(name[0 ..< IdLength]):
      ids.add(name[0 ..< IdLength])
  ok(ids)

proc freshId*(taken: seq[string], randomBytes: RandomBytes): Result[string, string] =
  ## A random id that is not taken. 32 divides 256, so every character of the
  ## alphabet is as likely as every other.
  for _ in 1 .. IdAttempts:
    let id = (?randomBytes(IdLength)).mapIt(IdAlphabet[int(it and 31)]).join
    if id notin taken:
      return ok(id)
  err("found no free id in " & $IdAttempts & " attempts")

proc draftFrom(title: string): Result[Draft, string] =
  if title == StdinTitle:
    return parseDraft(?readStdin()).mapErr(e => "stdin: " & e)
  ok(Draft(title: ?checkedLine(title, "title"), source: srcManual))

proc cmdAdd*(
    taskDir, title: string, effects: var Effects, randomBytes: RandomBytes = randomBytes
): Result[void, string] =
  let draft = ?draftFrom(title)
  let id = ?freshId(?takenIds(taskDir), randomBytes)
  let task = newTask(draft, id, timestampOf(getTime()))
  effects.add(
    writeTo(taskDir / taskFileName(id, slugFor(task.title)), renderTask(task))
  )
  effects.add(say(id))
  ok()
