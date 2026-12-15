## `nimject lint` (design-doc §7): every file of the task directory checked
## against §5.

import std/[algorithm, json, options, sequtils, strutils, sugar, tables]
import results
import ../cli
import ../context
import ../effects
import ../gitutils
import ../store
import ../sysio
import ../core/[ids, task, taskformat]

const ProblemsFound* = 2 ## The exit code when lint finds any problem.

type
  Problem* = object
    path*: string ## Relative to the repository root.
    problem*: string

  Findings = object
    problems: seq[Problem]
    unformatted: seq[TaskFile] ## Tasks that read, but not in canonical form.

func byPath(problems: seq[Problem]): seq[Problem] =
  ## Sorted by path; a file's own problems keep their order.
  problems.sorted((a, b) => cmp(a.path, b.path))

proc examine(taskDir, repoRoot: string): Result[Findings, string] =
  var findings: Findings
  var pathsById: OrderedTable[string, seq[string]]
  let listed = (?directoryListing(taskDir)).sorted((a, b) => cmp(a.path, b.path))
  for (path, regularFile) in listed:
    let name = extractFilename(path)
    if name.startsWith("."):
      continue
    let shown = relativePath(path, repoRoot)
    proc found(problem: string) =
      findings.problems.add(Problem(path: shown, problem: problem))

    if not regularFile:
      found("not a regular file; the task directory holds task files only")
      continue
    let maybeId = idOfFileName(name)
    if maybeId.isNone:
      found("not named like a task, <id>-<slug>.md")
      continue
    pathsById.mgetOrPut(maybeId.get, @[]).add(shown)
    let raw = readFileContents(path)
    if raw.isErr:
      found(raw.error)
      continue
    let task = taskIn(name, raw.get)
    if task.isErr:
      found(task.error)
      continue
    for entry in task.get.related:
      if leavesRepository(entry):
        found(notFromRoot(entry))
    if renderTask(task.get) != raw.get:
      findings.unformatted.add(TaskFile(path: path, task: task.get))
  for id, paths in pathsById:
    if paths.len > 1:
      for path in paths:
        findings.problems.add(
          Problem(
            path: path,
            problem:
              "id " & id & " is also the id of " & paths.filterIt(it != path).join(", "),
          )
        )
  ok(findings)

proc cmdLint*(
    ctx: Context, json, fix: bool, effects: var Effects
): Result[int, string] =
  ## Queues the problems found, one line each or one JSON array, and with
  ## `fix` the rewrite of every task that reads but is not in canonical form.
  ## The exit code is `ProblemsFound` when any problem remains.
  let taskDir = ?findTaskDir(ctx.workingDir)
  let repoRoot = ?findRepoRoot(ctx.workingDir)
  let findings = ?examine(taskDir, repoRoot)
  var problems = findings.problems
  for file in findings.unformatted:
    let shown = relativePath(file.path, repoRoot)
    if fix:
      effects.add(save(file))
      let note = shown & ": rewritten in canonical form"
      effects.add(
        if json:
          warn(note)
        else:
          say(note)
      )
    else:
      problems.add(
        Problem(
          path: shown,
          problem: "not in canonical form; `nimject lint --fix` rewrites it",
        )
      )
  problems = byPath(problems)
  if json:
    effects.add(say($ %problems))
  elif problems.len == 0:
    effects.add(say(relativePath(taskDir, repoRoot) & ": no problems"))
  else:
    for p in problems:
      effects.add(say(p.path & ": " & p.problem))
  ok(if problems.len > 0: ProblemsFound else: 0)

const LintCommand* = initCommand(
  name = "lint",
  summary = "Check every file in the task directory; exit 2 when any has a problem.",
  options = @[
    OptionSpec(long: "json", help: "print the problems as one JSON array"),
    OptionSpec(
      long: "fix",
      help: "rewrite tasks that read but are not in canonical form, canonically",
    ),
  ],
  handler = proc(
      call: tuple[json, fix: bool], effects: var Effects
  ): Result[int, string] =
    cmdLint(?systemContext(), call.json, call.fix, effects),
)
