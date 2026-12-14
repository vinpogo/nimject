import results
import ./cli
import ./effects
import ./sysio
import ./commands/[add, init, lifecycle, lint, list, show]

const
  NimblePkgVersion {.strdefine.} = "unknown"
  Nimject = initCli(
    name = "nimject",
    version = NimblePkgVersion,
    header = "nimject - tasks for coding agents, kept as Markdown in the repository",
    footer = "See design-doc.md for the contract.",
    commands = @[
      InitCommand, AddCommand, ListCommand, ShowCommand, StartCommand, SuspectCommand,
      ReopenCommand, DoneCommand, DropCommand, LintCommand,
    ],
  )

proc dispatch(args: seq[string], effects: var Effects): Result[int, string] =
  ## The exit code the command ends with, its effects queued but not yet
  ## performed.
  let invocation = ?Nimject.parse(args)
  case invocation.kind
  of ikPrint:
    effects.add(say(invocation.text))
    ok(0)
  of ikRun:
    invocation.handle(effects)

proc run(args: seq[string]): int =
  ## The one place a command's effects are performed.
  var effects: Effects
  let exitCode = dispatch(args, effects)
  perform(effects).isOkOr:
    writeError("nimject: " & error)
    return 1
  exitCode.valueOr:
    writeError("nimject: " & error)
    return 1

when isMainModule:
  quit(run(cliArgs()))
