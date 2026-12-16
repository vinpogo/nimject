import std/[options, strutils, unittest]
import results
import core/[task, taskformat]
import support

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
    let task = parseTask(taskText().replace("title: T", "title: yes")).get
    check task.title == "yes"
    check parseTask(taskText("origin: 00123\n")).get.origin == some("00123")

  test "empty optional keys are absent":
    let task = parseTask(taskText("origin:\nrelated: []\ndone_when: ~\n")).get
    check task.origin.isNone
    check task.related.len == 0
    check task.doneWhen.len == 0
    check parseTask(taskText("origin: []\n")).get.origin.isNone
    check parseTask(taskText("origin: \"\"\n")).get.origin.isNone

  test "the body is kept byte for byte, CRLF included":
    let body = "line one\r\n\r\n  indented ---\r\n---\r\n"
    check parseTask(taskText(body = body)).get.body == body

  test "a file ending right after the closing line has an empty body":
    check parseTask(taskText()[0 ..^ 2]).get.body == ""

  test "CRLF frontmatter is read":
    check parseTask(taskText().replace("\n", "\r\n")).get.title == "T"

suite "parse errors name the key":
  test "no frontmatter":
    check errorOf("# just markdown\n") == "does not begin with a `---` line"
    check errorOf("---\nid: k7m2q\n") == "has no closing `---` line"
    check errorOf("---\n---\n") == "frontmatter is empty"

  test "invalid YAML and a frontmatter that is not a mapping":
    check errorOf("---\na: : b\n---\n").startsWith("frontmatter is not valid YAML")
    check errorOf("---\n- a\n---\n") == "frontmatter must be a mapping, not a list"

  test "missing, unknown and duplicate keys":
    check errorOf(taskText().replace("title: T\n", "")) == "title: missing"
    check errorOf(taskText("priority: high\n")) == "unknown key 'priority'"
    check errorOf(taskText("title: again\n")).startsWith(
      "frontmatter is not valid YAML"
    )

  test "invalid values":
    check errorOf(taskText().replace("k7m2q", "K7M2Q")).startsWith("id: must be")
    check errorOf(taskText().replace("status: open", "status: done")) ==
      "status: must be one of open, active, suspected, not 'done'"
    check errorOf(taskText().replace("source: manual", "source: email")).startsWith(
      "source: must be one of"
    )
    check errorOf(taskText().replace("13:02:11Z\nsource", "13:02Z\nsource")).startsWith(
      "updated: must be a UTC time"
    )
    check errorOf(
      taskText().replace(
        "2026-12-14T13:02:11Z\nupdated", "2026-13-14T13:02:11Z\nupdated"
      )
    )
      .startsWith("created: must be a UTC time")
    check errorOf(taskText().replace("title: T", "title: [a]")) ==
      "title: must be text, not a list"
    check errorOf(taskText().replace("title: T", "title: \"\"")) ==
      "title: must not be empty"
    check errorOf(taskText().replace("title: T", "title: \"a\\nb\"")) ==
      "title: must be a single line"
    check errorOf(taskText("related: src\n")) == "related: must be a list, not 'src'"
    check errorOf(taskText("done_when:\n  - ok\n  - [x]\n")) ==
      "done_when[1]: must be text, not a list"

  test "evidence":
    check errorOf(taskText().replace("status: open", "status: suspected")) ==
      "evidence: a suspected task needs at least one"
    check errorOf(taskText("evidence:\n  - abc\n")) ==
      "evidence[0]: must be a mapping of commit and reason"
    check errorOf(taskText("evidence:\n  - commit: abc\n")) ==
      "evidence[0]: missing reason"
    check errorOf(taskText("evidence:\n  - commit: a\n    reason: b\n    by: me\n")) ==
      "evidence[0]: unknown key 'by'"

suite "canonical form":
  test "a canonical file is written back unchanged":
    check renderTask(parseTask(Canonical).get) == Canonical

  test "a file edited by hand is written canonically":
    let edited = taskText("done_when: [ a, b ]\norigin: 'x'\n", "body\n")
      .replace("id: k7m2q\n", "")
      .replace("---\ntitle", "---\nid: k7m2q\ntitle")
    check renderTask(parseTask(edited).get) ==
      taskText("origin: x\ndone_when:\n  - a\n  - b\n", "body\n")

  test "awkward values survive a round trip":
    for title in [
      "yes", "00123", "1e5", "0x1F", "- dash", "key: value", "ends with:", "has # hash",
      "a \"quote\" and \\ backslash", "tab\there", "ünïcødé ✓", "[bracket",
      "#hash", "@at", "50% done", "a", "y", "0o17", "inf", ".inf", "-.Inf", ".NaN",
      "2026-12-14", "1:20", "0b101", "=", "<<",
    ]:
      var task = parseTask(taskText()).get
      task.title = title.strip
      task.origin = some(title.strip)
      check parseTask(renderTask(task)) == Result[Task, string].ok(task)

proc titleLine(title: string): string =
  var task = parseTask(taskText()).get
  task.title = title
  renderTask(task).splitLines[2]

proc checkQuoted(titles: openArray[string]) =
  for title in titles:
    check titleLine(title) == "title: \"" & title & "\""

suite "values a YAML reader could take for something other than text":
  test "infinity and not-a-number, in any case and signed":
    checkQuoted(
      [".inf", ".Inf", ".INF", ".iNf", "+.inf", "-.inf", ".nan", ".NaN", ".NAN"]
    )

  test "YAML 1.1 dates and times":
    checkQuoted(
      [
        "2026-12-14", "2026-1-4", "2026-12-14T13:02:11Z", "2026-12-14t13:02:11.5",
        "2026-12-14 1:02:03 +01:00", "2026-12-14T13:02:11-5",
      ]
    )

  test "YAML 1.1 base-60 numbers":
    checkQuoted(["1:20", "190:20:30", "+1:20", "190:20:30.15", "1_000:05"])

  test "binary numbers":
    checkQuoted(["0b101", "0B1_0", "+0b1"])

  test "the YAML 1.1 value and merge keys":
    checkQuoted(["=", "<<"])

  test "text that only looks like them stays plain":
    for title in [
      "inference", "2026-12-14 release", "2026-12-14T", "ratio 1:20", "1:60", "0b",
      "0b102", "==", "<<<", "nan bread",
    ]:
      check titleLine(title) == "title: " & title

suite "drafts":
  test "source is manual unless given":
    let draft = parseDraft("---\ntitle: T\n---\nbody\n").get
    check draft.title == "T"
    check draft.source == srcManual
    check draft.body == "body\n"

  test "every key a draft may hold":
    let draft = parseDraft(
      "---\ntitle: T\nsource: harvest\norigin: o\nrelated: [a]\ndone_when:\n  - d\n---\n"
    ).get
    check draft.source == srcHarvest
    check draft.origin == some("o")
    check draft.related == @["a"]
    check draft.doneWhen == @["d"]

  test "keys nimject fills in are refused":
    check parseDraft("---\ntitle: T\nid: k7m2q\n---\n").error == "unknown key 'id'"
    check parseDraft("---\ntitle: T\nstatus: open\n---\n").error ==
      "unknown key 'status'"
    check parseDraft("---\nsource: manual\n---\n").error == "title: missing"

  test "related entries outside the repository are refused":
    check parseDraft("---\ntitle: T\nrelated: [/etc]\n---\n").error ==
      "related: '/etc' is not a path from the repository root"
    check parseDraft("---\ntitle: T\nrelated: [src/**/*.nim]\n---\n").isOk

  test "a task file with such entries still reads":
    check parseTask(taskText("related: [../x]\n")).get.related == @["../x"]

  test "a draft becomes an open task":
    let draft = Draft(title: "T", source: srcConversation, related: @["a"], body: "b")
    let task = newTask(draft, "k7m2q", "2026-12-14T13:02:11Z")
    check task.status == stOpen
    check task.created == "2026-12-14T13:02:11Z"
    check task.updated == task.created
    check task.related == @["a"]
    check parseTask(renderTask(task)).get == task

suite "related paths":
  test "paths from the repository root, globs included, stay inside":
    for entry in ["src/a.nim", "src", "**/*.md", "a..b/c", ".tasks", "./src"]:
      checkpoint entry
      check not leavesRepository(entry)

  test "absolute paths and .. leave it":
    for entry in [
      "/etc", "../x", "src/../../x", "src/..", "C:/x", "\\\\server\\x", "src\\..\\x"
    ]:
      checkpoint entry
      check leavesRepository(entry)
