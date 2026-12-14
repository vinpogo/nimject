import ./sysio
import ./effects
import ./cli
import results
import ./taskdir
import ./commands/init
import ./commands/add

const
  NimblePkgVersion {.strdefine.} = "unknown"
  Nimject = initCli(
    name = "nimject",
    version = NimblePkgVersion,
    header = "nimject - tasks for coding agents, kept as Markdown in the repository",
    footer = "See design-doc.md for the contract.",
    commands = @[
      initCommand(
        name = "init",
        summary = "Create the task directory at the root of the repository.",
        handler = proc(call: tuple[], effects: var Effects): Result[int, string] =
          ?cmdInit(?currentDirectory(), effects)
          ok(0),
      ),
      initCommand(
        name = "add",
        summary = "Create an open task and print its id.",
        arguments = @[
          ArgumentSpec(
            name: "title",
            help: "the task's title, or - to read a whole task from stdin",
          )
        ],
        handler = proc(
            call: tuple[title: string], effects: var Effects
        ): Result[int, string] =
          ?cmdAdd(?findTaskDir(?currentDirectory()), call.title, effects)
          ok(0),
      ),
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
