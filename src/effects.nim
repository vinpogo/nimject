## Everything nimject changes outside itself, as values. A command only queues
## these; the runner performs them, in order, once the command is done, or
## describes them instead.
##
## A command that fails still has what it queued performed before its error is
## reported, so a warning said ahead of a refusal is not lost. That is safe
## because a command queues a change only after its last step that can fail:
## what precedes a failure is only ever something said.

import results
import ./sysio

type
  EffectKind* = enum
    ekSay ## a line on stdout
    ekPrint ## text on stdout, exactly as given
    ekWarn ## a line on stderr
    ekWrite ## a file written whole, atomically
    ekCreateDirectory
    ekDelete ## a file deleted

  Effect* = object
    kind*: EffectKind
    path*: string ## What a write, a directory or a delete is about.
    text*: string ## What is said or printed, or the contents written.

  Effects* = seq[Effect]

func say*(line: string): Effect =
  Effect(kind: ekSay, text: line)

func print*(text: string): Effect =
  ## No newline added: a file printed comes out byte for byte.
  Effect(kind: ekPrint, text: text)

func warn*(line: string): Effect =
  Effect(kind: ekWarn, text: line)

func writeTo*(path, contents: string): Effect =
  Effect(kind: ekWrite, path: path, text: contents)

func createDirectory*(path: string): Effect =
  Effect(kind: ekCreateDirectory, path: path)

func deleteAt*(path: string): Effect =
  Effect(kind: ekDelete, path: path)

func changesFiles*(effect: Effect): bool =
  effect.kind in {ekWrite, ekCreateDirectory, ekDelete}

func describe*(effect: Effect): string =
  ## One line saying what performing `effect` would do.
  case effect.kind
  of ekSay:
    "say: " & effect.text
  of ekPrint:
    "print: " & effect.text
  of ekWarn:
    "warn: " & effect.text
  of ekWrite:
    "write " & effect.path & " (" & $effect.text.len & " bytes)"
  of ekCreateDirectory:
    "create directory " & effect.path
  of ekDelete:
    "delete " & effect.path

const DryRunNotice* = "dry run: nothing was written or deleted"

proc dryRun*(effects: Effects, base: string): Effects =
  ## What a dry run performs instead: every effect that changes files becomes
  ## a line on stderr saying what it would do, its path relative to `base`,
  ## and a last line says nothing changed. Everything said stays, so stdout is
  ## what a real run prints.
  for effect in effects:
    if effect.changesFiles:
      var shown = effect
      shown.path = relativePath(effect.path, base)
      result.add(warn("would " & describe(shown)))
    else:
      result.add(effect)
  result.add(warn(DryRunNotice))

proc perform*(effect: Effect): Result[void, string] =
  case effect.kind
  of ekSay:
    echo effect.text
    ok()
  of ekPrint:
    writeOutput(effect.text)
  of ekWarn:
    writeError(effect.text)
    ok()
  of ekWrite:
    writeFileContents(effect.path, effect.text)
  of ekCreateDirectory:
    makeDirectory(effect.path)
  of ekDelete:
    deleteFile(effect.path)

proc perform*(effects: Effects): Result[void, string] =
  ## In order, stopping at the first that fails.
  for effect in effects:
    ?perform(effect)
  ok()
