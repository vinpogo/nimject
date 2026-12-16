## A task (design-doc §5.2) and what it is made from. Pure: no I/O.

import std/[options, sequtils, strutils, times]
import results

type
  Status* = enum
    stOpen = "open"
    stActive = "active"
    stSuspected = "suspected"

  Source* = enum
    srcManual = "manual"
    srcConversation = "conversation"
    srcHarvest = "harvest"
    srcImport = "import"

  Evidence* = object
    commit*: string
    reason*: string

  Task* = object
    id*: string
    title*: string
    status*: Status
    created*: string
    updated*: string
    source*: Source
    origin*: Option[string]
    related*: seq[string]
    doneWhen*: seq[string]
    evidence*: seq[Evidence]
    body*: string ## Everything after the closing `---` line, byte for byte.

  Draft* = object ## What whoever adds a task says about it (§7, `add`).
    title*: string
    source*: Source
    origin*: Option[string]
    related*: seq[string]
    doneWhen*: seq[string]
    body*: string

const TimestampFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"

proc isTimestamp*(s: string): bool =
  s.len == 20 and catch(parse(s, TimestampFormat, utc())).isOk

proc timestampOf*(t: Time): string =
  t.utc.format(TimestampFormat)

proc timeOf*(timestamp: string): Result[Time, string] =
  let parsed = catch(parse(timestamp, TimestampFormat, utc()))
  if timestamp.len != 20 or parsed.isErr:
    return err("'" & timestamp & "' is not a timestamp")
  ok(parsed.get.toTime)

func parseStatus*(text: string): Result[Status, string] =
  for status in Status:
    if $status == text:
      return ok(status)
  err("'" & text & "' is not a status; one of " & toSeq(Status).mapIt($it).join(", "))

func leavesRepository*(related: string): bool =
  ## Whether a `related` entry is absolute or climbs out with `..`: §5.2 asks
  ## for paths from the repository root.
  related.startsWith("/") or related.startsWith("\\") or
    (related.len >= 2 and related[1] == ':') or
    related.replace('\\', '/').split('/').anyIt(it == "..")

func notFromRoot*(related: string): string =
  ## What is wrong with a `related` entry that `leavesRepository`.
  "related: '" & related & "' is not a path from the repository root"

func newTask*(draft: Draft, id, now: string): Task =
  ## The open task `draft` becomes, created `now`.
  Task(
    id: id,
    title: draft.title,
    status: stOpen,
    created: now,
    updated: now,
    source: draft.source,
    origin: draft.origin,
    related: draft.related,
    doneWhen: draft.doneWhen,
    body: draft.body,
  )
