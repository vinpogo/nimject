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
  ## directory is in, unless it is there already.
  let dir = (?findRepoRoot(ctx.workingDir)) / TaskDirName
  if directoryAt(dir):
    effects.add(say("The task directory is already at " & dir))
    return ok()
  if pathExists(dir):
    return err(dir & " exists and is not a directory")
  effects.add(createDirectory(dir))
  effects.add(writeTo(dir / KeepFileName, ""))
  effects.add(say("Created the task directory at " & dir))
  ok()

const InitCommand* = initCommand(
  name = "init",
  summary = "Create the task directory at the root of the repository.",
  handler = proc(call: tuple[], effects: var Effects): Result[int, string] =
    ?cmdInit(?systemContext(), effects)
    ok(0),
)
