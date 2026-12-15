## `nimject init` (design-doc §4, §7).

import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio

proc cmdInit*(ctx: Context, effects: var Effects): Result[void, string] =
  ## Creates the task directory at the root of the repository the working
  ## directory is in, unless it is there already. Names it relative to that
  ## root, as every other command names paths.
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let dir = repoRoot / TaskDirName
  let shown = relativePath(dir, repoRoot)
  if directoryAt(dir):
    effects.add(say("The task directory is already at " & shown))
    return ok()
  if pathExists(dir):
    return err(shown & " exists and is not a directory")
  effects.add(createDirectory(dir))
  effects.add(writeTo(dir / KeepFileName, ""))
  effects.add(say("Created the task directory at " & shown))
  ok()

const InitCommand* = initCommand(
  name = "init",
  summary = "Create the task directory at the root of the repository.",
  handler = proc(call: tuple[], effects: var Effects): Result[int, string] =
    ?cmdInit(?systemContext(), effects)
    ok(0),
)
