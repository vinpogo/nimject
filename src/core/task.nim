## A task (design-doc §5.2) and what it is made from. Pure: no I/O.

import std/[options, times]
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
