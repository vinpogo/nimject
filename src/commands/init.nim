import results
import ../sysio
import ../effects
import ../gitutils
import ../taskdir

proc cmdInit*(start: string, effects: var Effects): Result[void, string] =
  ## Creates the task directory at the root of the repository `start` is in,
  ## unless it is there already.
  let dir = (?findRepoRoot(start)) / TaskDirName
  if directoryAt(dir):
    effects.add(say("The task directory is already at " & dir))
    return ok()
  if pathExists(dir):
    return err(dir & " exists and is not a directory")
  effects.add(createDirectory(dir))
  effects.add(writeTo(dir / KeepFileName, ""))
  effects.add(say("Created the task directory at " & dir))
  ok()
