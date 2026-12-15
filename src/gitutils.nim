## Reading git. nimject never changes a repository's history: committing is
## left to whoever runs it.

import std/[options, strutils]
import ./sysio
import results

type
  FileChange* = object
    path*: string
    added*: Option[int] ## Lines; none for a binary file.
    deleted*: Option[int]

  Commit* = object
    hash*: string
    shortHash*: string
    time*: int64 ## Committer time, seconds since the epoch.
    subject*: string
    files*: seq[FileChange] ## Only those the log was limited to.

const FieldSeparator = '\x1f'

proc failed(args: seq[string], message: string): string =
  "git " & args.join(" ") & " failed: " & message.strip()

proc runGit*(args: seq[string]): Result[string, string] =
  ## What it prints on stdout, and nothing of what it says on stderr unless it
  ## fails.
  let ran = ?runCommand("git", args)
  if ran.exitCode != 0:
    return err(failed(args, ran.errorOutput))
  ok(ran.output)

proc repoRootOf*(start: string): Result[Option[string], string] =
  ## The root of the git repository `start` is in; none when it is in none,
  ## or is not a directory.
  let ran = ?runCommand("git", @["-C", start, "rev-parse", "--show-toplevel"])
  if ran.exitCode != 0:
    return ok(none(string))
  ok(some(?realPath(ran.output.strip())))

proc gitDirOf*(repoRoot: string): Result[string, string] =
  ## The repository's git directory: a worktree's own, for a linked worktree.
  ok((?runGit(@["-C", repoRoot, "rev-parse", "--absolute-git-dir"])).strip())

proc findRepoRoot*(start: string): Result[string, string] =
  ## The root of the git repository `start` is in.
  let maybeRoot = ?repoRootOf(start)
  if maybeRoot.isNone:
    return err("not inside a git repository: " & start)
  ok(maybeRoot.get)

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

proc hasCommits*(repoRoot: string): Result[bool, string] =
  ## Whether HEAD names a commit: a repository just created has none.
  let ran =
    ?runCommand("git", @["-C", repoRoot, "rev-parse", "--verify", "--quiet", "HEAD"])
  ok(ran.exitCode == 0)

func pathspecsFor*(related: seq[string], excluded: string): seq[string] =
  ## Git pathspecs for paths and globs relative to the repository root, with
  ## `excluded`, a directory relative to it, left out. `*` stays within a
  ## directory, `**` crosses them, and a directory stands for all it holds.
  for entry in related:
    result.add(":(top,glob)" & entry)
  result.add(":(top,exclude)" & excluded)

func lineCount(text: string): Option[int] =
  ## Numstat writes `-` for a binary file.
  let parsed = catch(parseInt(text))
  if parsed.isOk:
    some(parsed.get)
  else:
    none(int)

func fileChangeIn(entry: string): Option[FileChange] =
  ## One numstat entry: added, deleted and the path, tab-separated.
  let parts = entry.strip(trailing = false, chars = {'\n'}).split('\t', maxsplit = 2)
  if parts.len < 3:
    return none(FileChange)
  some(
    FileChange(path: parts[2], added: lineCount(parts[0]), deleted: lineCount(parts[1]))
  )

func commitIn(header: string): Option[Commit] =
  let fields = header.split(FieldSeparator)
  if fields.len < 4:
    return none(Commit)
  let time = catch(parseBiggestInt(fields[2]))
  if time.isErr:
    return none(Commit)
  some(
    Commit(
      hash: fields[0],
      shortHash: fields[1],
      time: time.get,
      subject: fields[3 ..^ 1].join($FieldSeparator),
    )
  )

func parseLog*(output: string): seq[Commit] =
  ## What `git log -z --numstat` prints with `LogFormat`. Every commit opens
  ## with an empty field: a path is never empty, so nothing else is.
  var fields = output.split('\0')
  var startsCommit = true
  for field in fields:
    if field.len == 0:
      startsCommit = true
    elif startsCommit:
      let maybeCommit = commitIn(field)
      if maybeCommit.isSome:
        result.add(maybeCommit.get)
      startsCommit = false
    elif result.len > 0:
      let maybeChange = fileChangeIn(field)
      if maybeChange.isSome:
        result[^1].files.add(maybeChange.get)

const LogFormat* = "%x00%H%x1f%h%x1f%ct%x1f%s"

proc commitsTouching*(
    repoRoot: string, pathspecs: seq[string], since: string
): Result[seq[Commit], string] =
  ## The commits HEAD contains, merges left out, that change a path
  ## `pathspecs` match and were committed at `since` or later (by git's
  ## reading of it), newest first, each with the matching files it changed.
  ok(
    parseLog(
      ?runGit(
        @[
          "-C",
          repoRoot,
          "log",
          "--no-merges",
          "--no-renames",
          "--numstat",
          "-z",
          "--format=" & LogFormat,
          "--since=" & since,
          "HEAD",
          "--",
        ] & pathspecs
      )
    )
  )

proc commitsDeleting*(
    repoRoot: string, pathspecs: seq[string]
): Result[seq[Commit], string] =
  ## The commits HEAD contains, merges left out, that delete a file
  ## `pathspecs` match, newest first, each with the matching files it deleted.
  ok(
    parseLog(
      ?runGit(
        @[
          "-C",
          repoRoot,
          "log",
          "--no-merges",
          "--no-renames",
          "--diff-filter=D",
          "--numstat",
          "-z",
          "--format=" & LogFormat,
          "HEAD",
          "--",
        ] & pathspecs
      )
    )
  )

proc filesAtHead*(repoRoot, directory: string): Result[seq[string], string] =
  ## The paths, relative to the repository root, of what `directory`, relative
  ## to it too, holds at HEAD; nothing when HEAD has no such directory.
  let listed = ?runGit(
    @[
      "-C",
      repoRoot,
      "ls-tree",
      "-z",
      "--name-only",
      "--full-name",
      "HEAD",
      "--",
      directory & "/",
    ]
  )
  var paths: seq[string]
  for path in listed.split('\0'):
    if path.len > 0:
      paths.add(path)
  ok(paths)

proc fileBefore*(repoRoot, hash, path: string): Result[string, string] =
  ## The file at `path`, relative to the repository root, byte for byte as it
  ## was in the first parent of commit `hash`.
  runGit(@["-C", repoRoot, "cat-file", "blob", hash & "^:" & path])

proc everMentioned*(
    repoRoot, text: string, pathspecs: seq[string]
): Result[bool, string] =
  ## Whether a commit HEAD contains added or removed `text`, taken literally,
  ## in a file `pathspecs` match.
  if not ?hasCommits(repoRoot):
    return ok(false)
  let found = ?runGit(
    @["-C", repoRoot, "log", "--format=%H", "-n", "1", "-S" & text, "HEAD", "--"] &
      pathspecs
  )
  ok(found.strip.len > 0)
