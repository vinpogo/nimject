## Reading git. nimject never changes a repository's history: committing is
## left to whoever runs it.

import std/strutils
import ./sysio
import results

proc failed(args: seq[string], message: string): string =
  "git " & args.join(" ") & " failed: " & message.strip()

proc runGit*(args: seq[string]): Result[string, string] =
  ## What it prints on stdout, and nothing of what it says on stderr unless it
  ## fails.
  let ran = ?runCommand("git", args)
  if ran.exitCode != 0:
    return err(failed(args, ran.errorOutput))
  ok(ran.output)

proc findRepoRoot*(start: string): Result[string, string] =
  ## The root of the git repository `start` is in.
  let ran = ?runCommand("git", @["-C", start, "rev-parse", "--show-toplevel"])
  if ran.exitCode != 0:
    return err("not inside a git repository: " & start)
  realPath(ran.output.strip())

proc commitHash*(repoRoot, revision: string): Result[string, string] =
  ## The full hash of the commit `revision` names in the repository.
  let refusal = "'" & revision & "' names no commit here"
  if revision.len == 0 or revision.startsWith("-"):
    return err(refusal)
  let ran = ?runCommand(
    "git", @["-C", repoRoot, "rev-parse", "--verify", "--quiet", revision & "^{commit}"]
  )
  if ran.exitCode != 0:
    return err(refusal)
  ok(ran.output.strip())
