## Task ids and the names of task files (design-doc §5.1).

import std/[options, sequtils, strutils]
import results

type RandomBytes* = proc(count: int): Result[seq[byte], string] ## `count` random bytes.

const
  IdAlphabet* = "0123456789abcdefghjkmnpqrstvwxyz"
  IdLength* = 5
  MinPrefixLength* = 2 ## The shortest prefix that may stand for an id.
  MaxSlugLength* = 40
  FallbackSlug = "task"
  IdAttempts = 100

func isValidId*(s: string): bool =
  s.len == IdLength and s.allIt(it in IdAlphabet)

func isValidSlug(s: string): bool =
  s.len in 1 .. MaxSlugLength and
    s.split('-').allIt(it.len > 0 and it.allIt(it in {'a' .. 'z', '0' .. '9'}))

func slugFor*(title: string): string =
  ## The title's ASCII words, lowercased and joined by `-`, as many as fit; a
  ## first word too long to fit is cut.
  var words: seq[string]
  var word = ""
  for c in title.toLowerAscii & " ":
    if c in {'a' .. 'z', '0' .. '9'}:
      word.add(c)
    elif word.len > 0:
      words.add(word)
      word = ""
  if words.len == 0:
    return FallbackSlug
  result = words[0][0 ..< min(words[0].len, MaxSlugLength)]
  for w in words[1 ..^ 1]:
    let grown = result & "-" & w
    if grown.len > MaxSlugLength:
      break
    result = grown

func taskFileName*(id, title: string): string =
  ## The name a new task file gets.
  id & "-" & slugFor(title) & ".md"

func idOfFileName*(name: string): Option[string] =
  ## The id a task file is named for, or none when `name` is not named like a
  ## task.
  if not name.endsWith(".md"):
    return
  let stem = name[0 ..^ 4]
  if stem.len < IdLength + 2 or stem[IdLength] != '-':
    return
  let id = stem[0 ..< IdLength]
  if isValidId(id) and isValidSlug(stem[IdLength + 1 ..^ 1]):
    some(id)
  else:
    none(string)

func idTakenBy*(name: string): Option[string] =
  ## The id a file's name starts with, named like a task or not: a new task
  ## never shares one with a file that is only misnamed.
  if name.len >= IdLength and isValidId(name[0 ..< IdLength]):
    some(name[0 ..< IdLength])
  else:
    none(string)

proc freshId*(taken: seq[string], randomBytes: RandomBytes): Result[string, string] =
  ## A random id that is not taken. 32 divides 256, so every character of the
  ## alphabet is as likely as every other.
  for _ in 1 .. IdAttempts:
    let id = (?randomBytes(IdLength)).mapIt(IdAlphabet[int(it and 31)]).join
    if id notin taken:
      return ok(id)
  err("found no free id in " & $IdAttempts & " attempts")
