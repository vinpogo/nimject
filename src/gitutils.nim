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
