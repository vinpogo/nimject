## `nimject reconcile` (design-doc §9): for every open task, the commits since
## it was created that touch its related paths. Reads only; judging is left
## to the agent.

import std/[json, options, sequtils, strutils, times]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio
import ../core/[task, taskjson]

type
  Anchored = object ## A task with related paths, and what history says about them.
    file: TaskFile
    commits: seq[Commit]
    failure: Option[string] ## Why its history could not be read.

  Report = object
    repoRoot: string
    anchored: seq[Anchored]
    unanchored: seq[TaskFile]

proc dateOf(commit: Commit): string =
  timestampOf(fromUnix(commit.time))

proc historyOf(repoRoot, taskDirPath: string, task: Task): Result[seq[Commit], string] =
  ## The commits since the task was created that touch its related paths. Git
  ## is asked for those since then, and the answer is checked to the second.
  for entry in task.related:
    if leavesRepository(entry):
      return err("related: '" & entry & "' is not a path from the repository root")
  let pathspecs = pathspecsFor(task.related, relativePath(taskDirPath, repoRoot))
  let commits = ?commitsTouching(repoRoot, pathspecs, task.created)
  ok(commits.filterIt(dateOf(it) >= task.created))

proc reportOn(ctx: Context, effects: var Effects): Result[Report, string] =
  let taskDir = ?findTaskDir(ctx.workingDir)
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let found = ?entries(taskDir)
  let historyExists = ?hasCommits(repoRoot)
  for problem in found.problems:
    effects.add(warn(problem))
  var report = Report(repoRoot: repoRoot)
  for file in found.taskFiles:
    if file.task.related.len == 0:
      report.unanchored.add(file)
      continue
    var anchored = Anchored(file: file)
    if historyExists:
      let history = historyOf(repoRoot, taskDir, file.task)
      if history.isOk:
        anchored.commits = history.get
      else:
        anchored.failure = some(history.error)
    report.anchored.add(anchored)
  ok(report)

func totals(commit: Commit): tuple[added, deleted: int] =
  for file in commit.files:
    result.added += file.added.get(0)
    result.deleted += file.deleted.get(0)

func size(file: FileChange): string =
  if file.added.isNone or file.deleted.isNone:
    "binary"
  else:
    "+" & $file.added.get & " -" & $file.deleted.get

func plural(count: int, noun: string): string =
  $count & " " & noun & (if count == 1: "" else: "s")

proc taskLine(file: TaskFile): string =
  file.task.id & " " & $file.task.status & "  " & file.task.title

proc commitLines(commit: Commit): seq[string] =
  let (added, deleted) = commit.totals
  result.add(
    "    " & commit.shortHash & " " & dateOf(commit) & "  " & commit.subject & "  (+" &
      $added & " -" & $deleted & " in " & plural(commit.files.len, "file") & ")"
  )
  for file in commit.files:
    result.add("      " & file.path & " " & file.size)

proc anchoredLines(report: Report, anchored: Anchored): seq[string] =
  let task = anchored.file.task
  result.add(taskLine(anchored.file))
  result.add(
    "  " & relativePath(anchored.file.path, report.repoRoot) & ", created " &
      task.created
  )
  result.add("  related: " & task.related.join(", "))
  for check in task.doneWhen:
    result.add("  done when: " & check)
  for evidence in task.evidence:
    result.add("  suspected: " & evidence.commit & " " & evidence.reason)
  if anchored.failure.isSome:
    result.add("  history unreadable: " & anchored.failure.get)
  elif anchored.commits.len == 0:
    result.add("  no commits since created")
  else:
    result.add("  " & plural(anchored.commits.len, "commit") & " since created:")
    for commit in anchored.commits:
      result.add(commitLines(commit))

proc text(report: Report): string =
  if report.anchored.len == 0 and report.unanchored.len == 0:
    return "No open tasks."
  var lines: seq[string]
  for anchored in report.anchored:
    lines.add(anchoredLines(report, anchored))
    lines.add("")
  if report.unanchored.len > 0:
    lines.add("Without related paths, judge by title:")
    for file in report.unanchored:
      lines.add("  " & taskLine(file))
  lines.join("\n").strip(leading = false)

proc taskJson(report: Report, file: TaskFile): JsonNode =
  result = file.task.toJson
  result["path"] = %relativePath(file.path, report.repoRoot)

func fileJson(file: FileChange): JsonNode =
  %*{
    "path": file.path,
    "added": (if file.added.isSome: %file.added.get else: newJNull()),
    "deleted": (if file.deleted.isSome: %file.deleted.get
    else: newJNull()),
  }

proc commitJson(commit: Commit): JsonNode =
  let (added, deleted) = commit.totals
  %*{
    "commit": commit.hash,
    "short": commit.shortHash,
    "date": dateOf(commit),
    "subject": commit.subject,
    "added": added,
    "deleted": deleted,
    "files": commit.files.map(fileJson),
  }

proc json(report: Report): JsonNode =
  %*{
    "tasks": report.anchored.mapIt(
      %*{
        "task": taskJson(report, it.file),
        "commits": it.commits.map(commitJson),
        "error": (if it.failure.isSome: %it.failure.get else: newJNull()),
      }
    ),
    "without_related": report.unanchored.mapIt(taskJson(report, it)),
  }

proc cmdReconcile*(
    ctx: Context, asJson: bool, effects: var Effects
): Result[void, string] =
  let report = ?reportOn(ctx, effects)
  effects.add(
    say(
      if asJson:
        $report.json
      else:
        report.text
    )
  )
  ok()

const ReconcileCommand* = initCommand(
  name = "reconcile",
  summary =
    "Show the commits since each open task was created that touch its related paths.",
  options = @[OptionSpec(long: "json", help: "print one JSON document instead")],
  handler = proc(call: tuple[json: bool], effects: var Effects): Result[int, string] =
    ?cmdReconcile(?systemContext(), call.json, effects)
    ok(0),
)
