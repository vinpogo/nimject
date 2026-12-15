import results
import ./cli
import ./effects
import ./gitutils
import ./sysio
import ./commands/[add, harvest, hook, init, lifecycle, lint, list, reconcile, show]

const
  NimblePkgVersion {.strdefine.} = "unknown"
  DryRunFlag = OptionSpec(
    long: "dry-run",
    help: "say on stderr what would be written or deleted; change nothing",
  )
  Nimject = initCli(
    name = "nimject",
    version = NimblePkgVersion,
    header = "nimject - tasks for coding agents, kept as Markdown in the repository",
    footer = "See design-doc.md for the contract.",
    commands = @[
      InitCommand, AddCommand, ListCommand, ShowCommand, StartCommand, SuspectCommand,
      ReopenCommand, DoneCommand, DropCommand, LintCommand, HarvestCommand,
      ReconcileCommand, HookCommand,
    ],
    flags = @[DryRunFlag],
  )

proc dispatch(
    args: seq[string], effects: var Effects, dryRun: var bool
): Result[int, string] =
  ## The exit code the command ends with, its effects queued but not yet
  ## performed.
  let invocation = ?Nimject.parse(args)
  case invocation.kind
  of ikPrint:
    effects.add(say(invocation.text))
    ok(0)
  of ikRun:
    dryRun = invocation.given(DryRunFlag.long)
    invocation.handle(effects)

proc dryRunBase(): string =
  ## Paths in a dry run are shown from the repository root, or from the
  ## working directory outside one.
  let here = currentDirectory().get(".")
  findRepoRoot(here).get(here)

proc run(args: seq[string]): int =
  ## The one place a command's effects are performed, or with `--dry-run`
  ## described instead.
  var effects: Effects
  var dryRun = false
  let exitCode = dispatch(args, effects, dryRun)
  if dryRun:
    effects = effects.dryRun(dryRunBase())
  perform(effects).isOkOr:
    writeError("nimject: " & error)
    return 1
  exitCode.valueOr:
    writeError("nimject: " & error)
    return 1

when isMainModule:
  quit(run(cliArgs()))
