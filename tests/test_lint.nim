import std/[json, os, strutils, unittest]
import results
import effects
import commands/lint
import support

proc lintIn(dir: string, json = false, fix = false): (int, Effects) =
  var effects: Effects
  let code = cmdLint(testContext(dir), json, fix, effects).get
  (code, effects)

proc lines(effects: Effects): seq[string] =
  for effect in effects:
    if effect.kind == ekSay:
      result.add(effect.text)

let
  canonical = taskText(body = "body\n")
  unformatted = taskText(body = "body\n").replace("title: T", "title: 'T'")

suite "nimject lint":
  test "a clean task directory: no problems, exit 0":
    let repo = freshTaskRepo("lint-clean")
    writeFile(repo / ".tasks" / "k7m2q-t.md", canonical)
    writeFile(repo / ".tasks" / ".gitkeep", "")
    check lintIn(repo) == (0, @[say(".tasks: no problems")])

  test "every kind of problem, one line each, by path, exit 2":
    let repo = freshTaskRepo("lint-problems")
    let dir = repo / ".tasks"
    writeFile(dir / "k7m2q-t.md", canonical)
    writeFile(dir / "k7m2q-again.md", canonical)
    writeFile(dir / "m8888-broken.md", "no frontmatter\n")
    writeFile(dir / "aaaaa-other-id.md", canonical)
    writeFile(dir / "notes.md", "")
    createDir(dir / "sub")
    writeFile(dir / ".gitkeep", "")
    let (code, effects) = lintIn(repo)
    check code == ProblemsFound
    check effects.written.len == 0
    check effects.lines ==
      @[
        ".tasks/aaaaa-other-id.md: id: 'k7m2q' does not match the file name",
        ".tasks/k7m2q-again.md: id k7m2q is also the id of .tasks/k7m2q-t.md",
        ".tasks/k7m2q-t.md: id k7m2q is also the id of .tasks/k7m2q-again.md",
        ".tasks/m8888-broken.md: does not begin with a `---` line",
        ".tasks/notes.md: not named like a task, <id>-<slug>.md",
        ".tasks/sub: not a regular file; the task directory holds task files only",
      ]

  test "related entries outside the repository, one line each, file otherwise kept":
    let repo = freshTaskRepo("lint-related")
    let dir = repo / ".tasks"
    writeFile(
      dir / "k7m2q-t.md",
      taskText("related:\n  - src/a.nim\n  - ../outside\n  - /etc\n", "body\n"),
    )
    writeFile(dir / "m8888-ok.md", canonical.replace("k7m2q", "m8888"))
    let (code, effects) = lintIn(repo)
    check code == ProblemsFound
    check effects.lines ==
      @[
        ".tasks/k7m2q-t.md: related: '../outside' is not a path from the repository root",
        ".tasks/k7m2q-t.md: related: '/etc' is not a path from the repository root",
      ]

  test "--fix leaves related entries alone and still reports them":
    let repo = freshTaskRepo("lint-related-fix")
    let path = repo / ".tasks" / "k7m2q-t.md"
    writeFile(path, taskText("related: ['../x']\n", "body\n"))
    let (code, effects) = lintIn(repo, fix = true)
    check code == ProblemsFound
    check effects.written.len == 1
    check effects.lines ==
      @[
        ".tasks/k7m2q-t.md: rewritten in canonical form",
        ".tasks/k7m2q-t.md: related: '../x' is not a path from the repository root",
      ]

  test "a task not in canonical form is a problem, which --fix rewrites":
    let repo = freshTaskRepo("lint-canonical")
    let path = repo / ".tasks" / "k7m2q-t.md"
    writeFile(path, unformatted)
    check lintIn(repo) == (
      ProblemsFound,
      @[
        say(
          ".tasks/k7m2q-t.md: not in canonical form; `nimject lint --fix` rewrites it"
        )
      ],
    )
    check lintIn(repo, fix = true) == (
      0,
      @[
        writeTo(path, canonical),
        say(".tasks/k7m2q-t.md: rewritten in canonical form"),
        say(".tasks: no problems"),
      ],
    )

  test "--fix rewrites what it can and reports the rest":
    let repo = freshTaskRepo("lint-fix-rest")
    writeFile(repo / ".tasks" / "k7m2q-t.md", unformatted)
    writeFile(repo / ".tasks" / "notes.md", "")
    let (code, effects) = lintIn(repo, fix = true)
    check code == ProblemsFound
    check effects.written == @[writeTo(repo / ".tasks" / "k7m2q-t.md", canonical)]
    check effects.lines[^1] == ".tasks/notes.md: not named like a task, <id>-<slug>.md"

  test "--json: one array on stdout, notes of fixes on stderr":
    let repo = freshTaskRepo("lint-json")
    writeFile(repo / ".tasks" / "k7m2q-t.md", unformatted)
    writeFile(repo / ".tasks" / "notes.md", "")
    let (code, effects) = lintIn(repo, json = true, fix = true)
    check code == ProblemsFound
    check effects.lines.len == 1
    check parseJson(effects.lines[0]) ==
      %*[
        {"path": ".tasks/notes.md", "problem": "not named like a task, <id>-<slug>.md"}
      ]
    check warn(".tasks/k7m2q-t.md: rewritten in canonical form") in effects
    check lintIn(freshTaskRepo("lint-json-clean"), json = true) == (0, @[say("[]")])

  test "paths are relative to the repository root, from anywhere in it":
    let repo = freshTaskRepo("lint-subdir")
    createDir(repo / "src")
    writeFile(repo / ".tasks" / "notes.md", "")
    check lintIn(repo / "src")[1].lines ==
      @[".tasks/notes.md: not named like a task, <id>-<slug>.md"]

  test "without a task directory":
    var effects: Effects
    check cmdLint(testContext(freshRepo("lint-no-dir")), false, false, effects).error ==
      "no task directory here or above; run `nimject init` to create one"

suite "nimject lint, end to end":
  test "exit 2 with the problems on stdout, then 0 once --fix has rewritten":
    let repo = freshTaskRepo("lint-e2e")
    writeFile(repo / ".tasks" / "k7m2q-t.md", unformatted)
    check nimject("lint", repo) ==
      (".tasks/k7m2q-t.md: not in canonical form; `nimject lint --fix` rewrites it", 2)
    check nimject("lint --fix", repo).code == 0
    check readFile(repo / ".tasks" / "k7m2q-t.md") == canonical
    check nimject("lint", repo) == (".tasks: no problems", 0)
