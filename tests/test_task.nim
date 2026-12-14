import std/[options, os, strutils, unittest]
import results
import task

const Canonical = """---
id: k7m2q
title: Retry on 429 in sync client
status: suspected
created: 2026-12-14T13:02:11Z
updated: 2026-12-14T14:00:00Z
source: harvest
origin: claude-code:3f2a/7c1e
related:
  - src/sync/client.ts
  - "**/*.ts"
done_when:
  - client retries 429 with backoff
evidence:
  - commit: 716ad57
    reason: "retry loop added in sync: see backoff()"
---
## Why
Deferred.
"""

proc minimal(extra = "", body = ""): string =
  "---\nid: k7m2q\ntitle: T\nstatus: open\ncreated: 2026-12-14T13:02:11Z\n" &
    "updated: 2026-12-14T13:02:11Z\nsource: manual\n" & extra & "---\n" & body

proc errorOf(raw: string): string =
  parseTask(raw).error

suite "parsing":
  test "a canonical file reads every key":
    let task = parseTask(Canonical).get
    check task.id == "k7m2q"
    check task.status == stSuspected
    check task.source == srcHarvest
    check task.origin == some("claude-code:3f2a/7c1e")
    check task.related == @["src/sync/client.ts", "**/*.ts"]
    check task.doneWhen == @["client retries 429 with backoff"]
    check task.evidence ==
      @[Evidence(commit: "716ad57", reason: "retry loop added in sync: see backoff()")]
    check task.body == "## Why\nDeferred.\n"

  test "values that YAML would read as numbers or booleans stay text":
    let task = parseTask(minimal().replace("title: T", "title: yes")).get
    check task.title == "yes"
    check parseTask(minimal("origin: 00123\n")).get.origin == some("00123")

  test "empty optional keys are absent":
    let task = parseTask(minimal("origin:\nrelated: []\ndone_when: ~\n")).get
    check task.origin.isNone
    check task.related.len == 0
    check task.doneWhen.len == 0

  test "the body is kept byte for byte, CRLF included":
    let body = "line one\r\n\r\n  indented ---\r\n---\r\n"
    check parseTask(minimal(body = body)).get.body == body

  test "a file ending right after the closing line has an empty body":
    check parseTask(minimal()[0 ..^ 2]).get.body == ""

  test "CRLF frontmatter is read":
    check parseTask(minimal().replace("\n", "\r\n")).get.title == "T"

suite "parse errors name the key":
  test "no frontmatter":
    check errorOf("# just markdown\n") == "does not begin with a `---` line"
    check errorOf("---\nid: k7m2q\n") == "has no closing `---` line"
    check errorOf("---\n---\n") == "frontmatter is empty"

  test "invalid YAML and a frontmatter that is not a mapping":
    check errorOf("---\na: : b\n---\n").startsWith("frontmatter is not valid YAML")
    check errorOf("---\n- a\n---\n") == "frontmatter must be a mapping, not a list"

  test "missing, unknown and duplicate keys":
    check errorOf(minimal().replace("title: T\n", "")) == "title: missing"
    check errorOf(minimal("priority: high\n")) == "unknown key 'priority'"
    check errorOf(minimal("title: again\n")).startsWith("frontmatter is not valid YAML")

  test "invalid values":
    check errorOf(minimal().replace("k7m2q", "K7M2Q")).startsWith("id: must be")
    check errorOf(minimal().replace("status: open", "status: done")) ==
      "status: must be one of open, active, suspected, not 'done'"
    check errorOf(minimal().replace("source: manual", "source: email")).startsWith(
      "source: must be one of"
    )
    check errorOf(minimal().replace("13:02:11Z\nsource", "13:02Z\nsource")).startsWith(
      "updated: must be a UTC time"
    )
    check errorOf(
      minimal().replace(
        "2026-12-14T13:02:11Z\nupdated", "2026-13-14T13:02:11Z\nupdated"
      )
    )
      .startsWith("created: must be a UTC time")
    check errorOf(minimal().replace("title: T", "title: [a]")) ==
      "title: must be text, not a list"
    check errorOf(minimal().replace("title: T", "title: \"\"")) ==
      "title: must not be empty"
    check errorOf(minimal().replace("title: T", "title: \"a\\nb\"")) ==
      "title: must be a single line"
    check errorOf(minimal("related: src\n")) == "related: must be a list, not 'src'"
    check errorOf(minimal("done_when:\n  - ok\n  - [x]\n")) ==
      "done_when[1]: must be text, not a list"

  test "evidence":
    check errorOf(minimal().replace("status: open", "status: suspected")) ==
      "evidence: a suspected task needs at least one"
    check errorOf(minimal("evidence:\n  - abc\n")) ==
      "evidence[0]: must be a mapping of commit and reason"
    check errorOf(minimal("evidence:\n  - commit: abc\n")) ==
      "evidence[0]: missing reason"
    check errorOf(minimal("evidence:\n  - commit: a\n    reason: b\n    by: me\n")) ==
      "evidence[0]: unknown key 'by'"

suite "canonical form":
  test "a canonical file is written back unchanged":
    check renderTask(parseTask(Canonical).get) == Canonical

  test "a file edited by hand is written canonically":
    let edited = minimal("done_when: [ a, b ]\norigin: 'x'\n", "body\n")
      .replace("id: k7m2q\n", "")
      .replace("---\ntitle", "---\nid: k7m2q\ntitle")
    check renderTask(parseTask(edited).get) ==
      minimal("origin: x\ndone_when:\n  - a\n  - b\n", "body\n")

  test "awkward values survive a round trip":
    for title in [
      "yes", "00123", "1e5", "0x1F", "- dash", "key: value", "ends with:", "has # hash",
      "a \"quote\" and \\ backslash", "tab\there", "ünïcødé ✓", "[bracket",
      "#hash", "@at", "50% done", "a", "y", "0o17", "inf",
    ]:
      var task = parseTask(minimal()).get
      task.title = title.strip
      task.origin = some(title.strip)
      check parseTask(renderTask(task)) == Result[Task, string].ok(task)

suite "file names":
  test "ids and slugs":
    check isValidId("k7m2q")
    check not isValidId("k7m2")
    check not isValidId("k7m2i")
    check slugFor("Retry on 429 in sync client!") == "retry-on-429-in-sync-client"
    check slugFor("Ship a Claude Code plugin with skill and hooks") ==
      "ship-a-claude-code-plugin-with-skill-and"
    check slugFor("日本語") == "task"
    check taskFileName("k7m2q", "retry") == "k7m2q-retry.md"

  test "the id a file is named for":
    check idOfFileName("k7m2q-retry-on-429.md") == some("k7m2q")
    check idOfFileName("k7m2q.md").isNone
    check idOfFileName("k7m2q-.md").isNone
    check idOfFileName("k7m2q-Retry.md").isNone
    check idOfFileName("k7m2q-retry.txt").isNone
    check idOfFileName("README.md").isNone

suite "reading files":
  let dir = getTempDir() / "nimject-test-task"
  setup:
    removeDir(dir)
    createDir(dir)

  test "errors name the file":
    let path = dir / "k7m2q-t.md"
    writeFile(path, minimal().replace("status: open", "status: done"))
    check readTask(path).error.startsWith(path & ": status:")

  test "the id must match the file name":
    let path = dir / "aaaaa-t.md"
    writeFile(path, minimal())
    check readTask(path).error == path & ": id: 'k7m2q' does not match the file name"

  test "a file not named like a task":
    check readTask(dir / "notes.md").error.endsWith(
      "not named like a task, <id>-<slug>.md"
    )

  test "every task of the repository's own task directory reads":
    for kind, path in walkDir(currentSourcePath().parentDir.parentDir / ".tasks"):
      checkpoint path
      check readTask(path).isOk
